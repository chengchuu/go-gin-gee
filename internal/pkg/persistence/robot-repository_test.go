package persistence

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"sync/atomic"
	"testing"

	"github.com/chengchuu/go-gin-gee/internal/pkg/config"
	models "github.com/chengchuu/go-gin-gee/internal/pkg/models/sites"
	"github.com/chengchuu/go-gin-gee/pkg/logger"
)

func TestBuildHealthCheckMarkdownPreservesContent(t *testing.T) {
	healthySites := []SiteStatus{
		{Name: "Alpha", Code: 200, Link: "https://alpha.example"},
	}
	failedSites := []SiteStatus{
		{Name: "Beta", Code: 503, Link: "https://beta.example"},
	}

	got := buildHealthCheckMarkdown(healthySites, failedSites)
	want := "Robot Check Result:\n" +
		"All: 2 | Passed: 1 | Failed: 1\n" +
		"Alpha OK\n" +
		"Beta FAIL\n" +
		"Error Code: 503\n" +
		"Link: <https://beta.example>"

	if got != want {
		t.Fatalf("buildHealthCheckMarkdown() = %q, want %q", got, want)
	}
}

func TestBuildHealthCheckMarkdownPreservesLinksForDuplicateNames(t *testing.T) {
	failed := []SiteStatus{
		{Name: "API", Code: 502, Link: "https://first.example"},
		{Name: "API", Code: 503, Link: "https://second.example"},
	}
	got := buildHealthCheckMarkdown(nil, failed)
	want := "API FAIL\nError Code: 502\nLink: <https://first.example>\n" +
		"API FAIL\nError Code: 503\nLink: <https://second.example>"
	if !strings.HasSuffix(got, want) {
		t.Fatalf("incorrect failure links: %q", got)
	}
}

func TestBuildHealthCheckMarkdownLimitsPassedSites(t *testing.T) {
	healthySites := []SiteStatus{
		{Name: "Delta", Code: 200, Link: "https://delta.example"},
		{Name: "Alpha", Code: 200, Link: "https://alpha.example"},
		{Name: "Charlie", Code: 200, Link: "https://charlie.example"},
		{Name: "Bravo", Code: 200, Link: "https://bravo.example"},
	}
	got := buildHealthCheckMarkdown(healthySites, nil)
	want := "Robot Check Result:\n" +
		"All: 4 | Passed: 4 | Failed: 0\n" +
		"Alpha OK\n" +
		"Bravo OK\n" +
		"Charlie OK"

	if got != want {
		t.Fatalf("buildHealthCheckMarkdown() = %q, want %q", got, want)
	}
	if strings.Contains(got, "Delta OK") {
		t.Fatalf("buildHealthCheckMarkdown() included more than %d passed sites: %q", displayedPassedSitesLimit, got)
	}
}

func TestGetWebSiteStatusUsesNoRedirectPolicyForExpected301(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/redirect-301", "/redirect-200":
			http.Redirect(w, r, "/ok", http.StatusMovedPermanently)
		case "/ok":
			w.WriteHeader(http.StatusOK)
		default:
			http.NotFound(w, r)
		}
	}))
	defer server.Close()

	sites := &Sites{
		List: map[string]SiteStatus{
			server.URL + "/redirect-301": {Name: "Redirect Expected", Code: http.StatusMovedPermanently},
			server.URL + "/redirect-200": {Name: "Redirect Followed", Code: http.StatusOK},
		},
	}

	healthySites, failSites, err := sites.getWebSiteStatus()
	if err != nil {
		t.Fatalf("getWebSiteStatus() error = %v", err)
	}
	if len(*failSites) != 0 {
		t.Fatalf("failSites = %+v, want empty", *failSites)
	}
	if len(*healthySites) != 2 {
		t.Fatalf("healthySites length = %d, want 2", len(*healthySites))
	}
}

func TestSiteWithoutExpectedCodeDoesNotPassOnRequestFailure(t *testing.T) {
	const link = "http://[invalid"
	sites := &Sites{List: map[string]SiteStatus{link: {Name: "Unreachable"}}}
	healthy, failed, err := sites.getWebSiteStatus()
	if err != nil {
		t.Fatal(err)
	}
	if len(*healthy) != 0 || len(*failed) != 1 || (*failed)[0].Code != 0 || (*failed)[0].Link != link {
		t.Fatalf("request failure reported incorrectly: healthy=%v, failed=%v", *healthy, *failed)
	}
}

func TestGetWebSiteStatusRedirectCookiesAndLimit(t *testing.T) {
	var loopRequests atomic.Int32
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/start":
			http.SetCookie(w, &http.Cookie{Name: "session", Value: "fixture"})
			http.Redirect(w, r, "/end", http.StatusFound)
		case "/end":
			if cookie, err := r.Cookie("session"); err != nil || cookie.Value != "fixture" {
				w.WriteHeader(http.StatusUnauthorized)
			}
		case "/loop":
			loopRequests.Add(1)
			http.Redirect(w, r, "/loop", http.StatusFound)
		default:
			http.NotFound(w, r)
		}
	}))
	defer server.Close()

	sites := &Sites{List: map[string]SiteStatus{
		server.URL + "/start": {Name: "Session", Code: http.StatusOK},
		server.URL + "/loop":  {Name: "Loop", Code: http.StatusOK},
	}}
	healthy, failed, err := sites.getWebSiteStatus()
	if err != nil {
		t.Fatal(err)
	}
	if len(*healthy) != 1 || (*healthy)[0].Name != "Session" {
		t.Fatalf("expected successful redirect with cookie, got %v", *healthy)
	}
	if loopRequests.Load() != 10 || len(*failed) != 1 || (*failed)[0].Code != 0 || (*failed)[0].Link != server.URL+"/loop" {
		t.Fatalf("loop requests = %d, failed = %v", loopRequests.Load(), *failed)
	}
}

func TestClearCheckResultSkipsNotificationWhenDiscordConfigMissing(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
	}))
	defer server.Close()

	tempDir := t.TempDir()
	if err := os.Mkdir(filepath.Join(tempDir, "log"), 0755); err != nil {
		t.Fatalf("failed to create temp log directory: %v", err)
	}
	oldWd, err := os.Getwd()
	if err != nil {
		t.Fatalf("failed to get working directory: %v", err)
	}
	if err := os.Chdir(tempDir); err != nil {
		t.Fatalf("failed to enter temp directory: %v", err)
	}
	defer os.Chdir(oldWd)

	oldConfig := config.Config
	config.Config = &config.Configuration{}
	defer func() { config.Config = oldConfig }()

	webSites := []models.WebSite{
		{Name: "Alpha", Link: server.URL, Code: http.StatusOK},
	}
	message, err := (&Sites{}).ClearCheckResult(&webSites)
	if err != nil {
		t.Fatalf("ClearCheckResult() error = %v, want nil when webhook config is missing", err)
	}
	want := "Robot Check Result:\nAll: 1 | Passed: 1 | Failed: 0\nAlpha OK"
	if message.Content != want {
		t.Fatalf("message.Content = %q, want %q", message.Content, want)
	}
}

func TestConcurrentHealthChecksKeepSeparateResults(t *testing.T) {
	t.Chdir(t.TempDir())
	if err := os.Mkdir("log", 0700); err != nil {
		t.Fatal(err)
	}
	logger.Init()
	previous := config.Config
	config.Config = &config.Configuration{}
	t.Cleanup(func() { config.Config = previous })
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusOK)
	}))
	defer server.Close()

	var wg sync.WaitGroup
	for _, name := range []string{"Scheduled", "Manual"} {
		wg.Go(func() {
			sites := []models.WebSite{{Name: name, Link: server.URL + "/" + name, Code: http.StatusOK}}
			message, err := GetRobotRepository().ClearCheckResult(&sites)
			if err != nil {
				t.Error(err)
				return
			}
			if message.Content != "Robot Check Result:\nAll: 1 | Passed: 1 | Failed: 0\n"+name+" OK" {
				t.Errorf("unexpected report for %s: %q", name, message.Content)
			}
		})
	}
	wg.Wait()
	report, err := os.ReadFile(filepath.Join("log", "robot.html"))
	if err != nil {
		t.Fatal(err)
	}
	html := string(report)
	if strings.Contains(html, "Scheduled") == strings.Contains(html, "Manual") || !strings.HasSuffix(strings.TrimSpace(html), "</html>") {
		t.Error("expected one complete health report")
	}
}

func TestSendDiscordWebhookSendsExpectedRequestAndAccepts204(t *testing.T) {
	expectedContent := "Robot Check Result:\nAll: 1 | Passed: 1 | Failed: 0\nAlpha OK"
	requests := 0
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		requests++
		if r.Method != http.MethodPost {
			t.Errorf("method = %s, want %s", r.Method, http.MethodPost)
		}
		if r.URL.Path != "/api/webhooks/test-id/test-token" {
			t.Errorf("path = %s, want /api/webhooks/test-id/test-token", r.URL.Path)
		}
		if got := r.Header.Get("Content-Type"); !strings.HasPrefix(got, "application/json") {
			t.Errorf("content-type = %s, want application/json", got)
		}

		var payload DiscordMessage
		if err := json.NewDecoder(r.Body).Decode(&payload); err != nil {
			t.Fatalf("failed to decode request body: %v", err)
		}
		if payload.Content != expectedContent {
			t.Errorf("payload content = %q, want %q", payload.Content, expectedContent)
		}

		w.WriteHeader(http.StatusNoContent)
	}))
	defer server.Close()

	oldBaseURL := discordWebhookBaseURL
	discordWebhookBaseURL = server.URL + "/api/webhooks"
	defer func() { discordWebhookBaseURL = oldBaseURL }()

	webhookURL := buildDiscordWebhookURL("test-id", "test-token")
	err := sendDiscordWebhook(webhookURL, DiscordMessage{Content: expectedContent})
	if err != nil {
		t.Fatalf("sendDiscordWebhook() error = %v", err)
	}
	if requests != 1 {
		t.Fatalf("requests = %d, want 1", requests)
	}
}

func TestSendDiscordWebhookReturnsBodyForNon2xx(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.Error(w, "invalid webhook", http.StatusBadRequest)
	}))
	defer server.Close()

	err := sendDiscordWebhook(server.URL, DiscordMessage{Content: "Robot Check Result:\nAll: 0 | Passed: 0 | Failed: 0"})
	if err == nil {
		t.Fatal("sendDiscordWebhook() error = nil, want error")
	}
	if err.Error() != "discord webhook returned status 400: invalid webhook" {
		t.Fatalf("error = %q, want status and trimmed response body", err)
	}
}

func TestSendDiscordWebhookRequestFailuresHideURL(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Length", "10")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("short"))
	}))
	defer server.Close()

	for _, url := range []string{"http://[invalid/test-token", server.URL + "/test-token"} {
		err := sendDiscordWebhook(url, DiscordMessage{Content: "test"})
		if err == nil || err.Error() != "discord webhook request failed" {
			t.Fatalf("expected a sanitized request failure, got %v", err)
		}
	}
}

func TestGetDiscordWebhookConfigFromConfig(t *testing.T) {
	oldConfig := config.Config
	config.Config = &config.Configuration{
		Data: config.DataConfiguration{
			WebhookID:    "config-id",
			WebhookToken: "config-token",
		},
	}
	defer func() { config.Config = oldConfig }()

	webhookID, webhookToken, err := getDiscordWebhookConfig()
	if err != nil {
		t.Fatalf("getDiscordWebhookConfig() error = %v", err)
	}
	if webhookID != "config-id" {
		t.Fatalf("webhookID = %q, want config-id", webhookID)
	}
	if webhookToken != "config-token" {
		t.Fatalf("webhookToken = %q, want config-token", webhookToken)
	}
}

func TestGetDiscordWebhookConfigMissing(t *testing.T) {
	oldConfig := config.Config
	config.Config = &config.Configuration{}
	defer func() { config.Config = oldConfig }()

	_, _, err := getDiscordWebhookConfig()
	if err == nil {
		t.Fatal("getDiscordWebhookConfig() error = nil, want error")
	}
	if !strings.Contains(err.Error(), "discord webhook id or token is empty") {
		t.Fatalf("error = %q, want missing webhook config error", err.Error())
	}
}
