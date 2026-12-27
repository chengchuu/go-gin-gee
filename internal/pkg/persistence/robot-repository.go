package persistence

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/cookiejar"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"text/template"
	"time"

	"github.com/chengchuu/go-gin-gee/internal/pkg/config"
	models "github.com/chengchuu/go-gin-gee/internal/pkg/models/sites"
	"github.com/chengchuu/go-gin-gee/pkg/logger"
	"golang.org/x/net/publicsuffix"
)

const (
	displayedPassedSitesLimit = 3
)

var discordWebhookBaseURL = "https://discord.com/api/webhooks"

var errDiscordWebhookConfigMissing = errors.New("discord webhook id or token is empty")
var errDiscordWebhookRequestFailed = errors.New("discord webhook request failed")

func IsDiscordWebhookConfigMissing(err error) bool {
	return errors.Is(err, errDiscordWebhookConfigMissing)
}

type Sites struct {
	List map[string]SiteStatus
}

type SiteStatus struct {
	Name string
	Code int
	Link string
}

type ReportData struct {
	Timestamp    string
	HealthyCount int
	FailedCount  int
	TotalCount   int
	HealthySites []SiteStatus
	FailedSites  []SiteStatus
}

type DiscordMessage struct {
	Content string `json:"content"`
}

var robotRepository = &Sites{}
var reportMu sync.Mutex

func GetRobotRepository() *Sites {
	return robotRepository
}

func newRobotHTTPClient() *http.Client {
	// Keep redirect cookies local to each check run or webhook request.
	jar, _ := cookiejar.New(&cookiejar.Options{PublicSuffixList: publicsuffix.List})
	return &http.Client{Timeout: 5 * time.Second, Jar: jar}
}

func (r *Sites) getWebSiteStatus() (*[]SiteStatus, *[]SiteStatus, error) {
	healthySites := []SiteStatus{}
	failSites := []SiteStatus{}
	redirectClient := newRobotHTTPClient()
	noRedirectClient := newRobotHTTPClient()
	noRedirectClient.CheckRedirect = func(*http.Request, []*http.Request) error {
		return http.ErrUseLastResponse
	}
	for url, status := range r.List {
		resCode := 0
		client := redirectClient
		if status.Code == http.StatusMovedPermanently {
			client = noRedirectClient
		}
		resp, err := client.Get(url)
		if err != nil {
			logger.Error("error: %v", err)
		} else {
			resCode = resp.StatusCode
			resp.Body.Close()
		}
		if err == nil && status.Code == resCode {
			healthySites = append(healthySites, status)
		} else {
			failSites = append(failSites, SiteStatus{status.Name, resCode, url})
		}
	}
	return &healthySites, &failSites, nil
}

func (r *Sites) ClearCheckResult(WebSites *[]models.WebSite) (*DiscordMessage, error) {
	reportData := ReportData{
		Timestamp:    "",
		HealthyCount: 0,
		FailedCount:  0,
		TotalCount:   0,
		HealthySites: []SiteStatus{},
		FailedSites:  []SiteStatus{},
	}
	if len(*WebSites) == 0 {
		return nil, errors.New("WebSites is empty")
	}
	// Scheduled and manual checks can run concurrently on the same repository.
	sites := Sites{List: make(map[string]SiteStatus, len(*WebSites))}
	for _, site := range *WebSites {
		sites.List[site.Link] = SiteStatus{site.Name, site.Code, site.Link}
	}
	healthySites, failSites, err := sites.getWebSiteStatus()
	if err != nil {
		logger.Error("error: %v", err)
	}
	// Prepare Report Data
	reportData.Timestamp = time.Now().Format("2006-01-02 15:04:05")
	reportData.HealthySites = *healthySites
	reportData.HealthyCount = len(*healthySites)
	reportData.FailedSites = *failSites
	reportData.FailedCount = len(*failSites)
	reportData.TotalCount = len(*healthySites) + len(*failSites)
	// Parse template
	tmpl, err := template.New("report").Parse(HTMLTemplate)
	if err != nil {
		return nil, err
	}
	var report bytes.Buffer
	if err := tmpl.Execute(&report, reportData); err != nil {
		return nil, err
	}
	reportMu.Lock()
	err = os.WriteFile(filepath.Join("log", "robot.html"), report.Bytes(), 0666)
	reportMu.Unlock()
	if err != nil {
		return nil, err
	}

	mdStr := buildHealthCheckMarkdown(*healthySites, *failSites)
	message := DiscordMessage{
		Content: mdStr,
	}

	if err := r.SendDiscordMessage(message); err != nil {
		if errors.Is(err, errDiscordWebhookConfigMissing) {
			logger.Warn("discord webhook config is empty, skip sending notification")
			return &message, nil
		}
		logger.Error("error: %v", err)
		return nil, err
	}
	return &message, nil
}

func (r *Sites) SendDiscordMessage(message DiscordMessage) error {
	webhookID, webhookToken, err := getDiscordWebhookConfig()
	if err != nil {
		return err
	}
	webhookURL := buildDiscordWebhookURL(webhookID, webhookToken)
	return sendDiscordWebhook(webhookURL, message)
}

func buildHealthCheckMarkdown(healthySites, failSites []SiteStatus) string {
	successNames := make([]string, 0, len(healthySites))
	for _, site := range healthySites {
		successNames = append(successNames, site.Name)
	}
	// Sort Success Names
	sort.Strings(successNames)
	displayedSuccessNames := successNames
	if len(displayedSuccessNames) > displayedPassedSitesLimit {
		displayedSuccessNames = displayedSuccessNames[:displayedPassedSitesLimit]
	}
	mdStr := fmt.Sprintf(
		"Robot Check Result:\nAll: %d | Passed: %d | Failed: %d\n",
		len(healthySites)+len(failSites),
		len(healthySites),
		len(failSites),
	)
	for _, name := range displayedSuccessNames {
		mdStr += fmt.Sprintf("%s OK\n", name)
	}
	for _, site := range failSites {
		mdStr += fmt.Sprintf(
			"%s FAIL\n"+
				"Error Code: %d\n"+
				"Link: <%s>\n",
			site.Name,
			site.Code,
			site.Link,
		)
	}
	return strings.TrimSuffix(mdStr, "\n")
}

func getDiscordWebhookConfig() (string, string, error) {
	webhookID := ""
	webhookToken := ""
	conf := config.GetConfig()
	if conf != nil {
		webhookID = conf.Data.WebhookID
		webhookToken = conf.Data.WebhookToken
	}

	if webhookID == "" || webhookToken == "" {
		return "", "", errDiscordWebhookConfigMissing
	}
	return webhookID, webhookToken, nil
}

func buildDiscordWebhookURL(webhookID, webhookToken string) string {
	return fmt.Sprintf(
		"%s/%s/%s",
		strings.TrimRight(discordWebhookBaseURL, "/"),
		webhookID,
		webhookToken,
	)
}

func sendDiscordWebhook(webhookURL string, message DiscordMessage) error {
	payload, err := json.Marshal(message)
	if err != nil {
		return err
	}
	resp, err := newRobotHTTPClient().Post(webhookURL, "application/json", bytes.NewReader(payload))
	if err != nil {
		// The URL in a transport error contains the webhook token.
		return errDiscordWebhookRequestFailed
	}
	defer resp.Body.Close()

	if resp.StatusCode < http.StatusOK || resp.StatusCode >= http.StatusMultipleChoices {
		body, err := io.ReadAll(resp.Body)
		if err != nil {
			return errDiscordWebhookRequestFailed
		}
		return fmt.Errorf("discord webhook returned status %d: %s", resp.StatusCode, bytes.TrimSpace(body))
	}
	if _, err := io.Copy(io.Discard, resp.Body); err != nil {
		return errDiscordWebhookRequestFailed
	}
	return nil
}
