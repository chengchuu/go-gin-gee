package config

import (
	"encoding/json"
	"flag"
	"os"

	modelsLink "github.com/chengchuu/go-gin-gee/internal/pkg/models/link"
	modelsS "github.com/chengchuu/go-gin-gee/internal/pkg/models/sites"
	"github.com/chengchuu/go-gin-gee/pkg/logger"
)

var Config *Configuration

type Configuration struct {
	Server   ServerConfiguration
	Database DatabaseConfiguration
	Data     DataConfiguration
}

type ServerConfiguration struct {
	Port string
	Mode string
}

type DatabaseConfiguration struct {
	Driver       string
	Dbname       string
	Username     string
	Password     string
	Host         string
	Port         string
	MaxLifetime  int
	MaxOpenConns int
	MaxIdleConns int
}

type DataConfiguration struct {
	EnableCORS          string
	WebhookID           string
	WebhookToken        string
	EnableWebhookAPI    string
	WebhookAPIKeys      []string
	CommonAPIKeys       []string
	LinkRedirectPageURL string
	KVAPIKeys           []string
	BaseURL             string
	AgentRecordsPath    string
	Sites               []modelsS.WebSite
	SpecialLinks        []modelsLink.SpecialLink
}

// Setup loads the selected JSON file and applies the BASE_URL override.
func Setup() {
	flags := flag.NewFlagSet(os.Args[0], flag.ExitOnError)
	configPath := flags.String("config-path", "data/config.json", "path of configuration")
	flags.Parse(os.Args[1:])

	configuration, err := loadConfiguration(*configPath)
	if err != nil {
		logger.Fatal("Invalid configuration in %s: %v", *configPath, err)
	}
	Config = configuration
}

func loadConfiguration(path string) (*Configuration, error) {
	// Set defaults before decoding so explicit empty switch values are preserved.
	configuration := &Configuration{
		Data: DataConfiguration{EnableCORS: "off", EnableWebhookAPI: "off"},
	}
	content, err := os.ReadFile(path)
	if err == nil {
		err = json.Unmarshal(content, configuration)
		// Unlike malformed JSON or a non-object root, a field type error
		// can leave a partially decoded configuration. Never publish it.
		if typeErr, ok := err.(*json.UnmarshalTypeError); ok && typeErr.Field != "" {
			return nil, err
		}
	}
	if err != nil {
		logger.Warn("Cannot load %s, using default configuration: %v", path, err)
	}

	if baseURL := os.Getenv("BASE_URL"); baseURL != "" {
		configuration.Data.BaseURL = baseURL
	}
	if configuration.Server.Port == "" {
		configuration.Server.Port = "3000"
	}
	if configuration.Server.Mode == "" {
		configuration.Server.Mode = "release"
	}

	return configuration, nil
}

// GetConfig helps you to get configuration data
func GetConfig() *Configuration {
	if Config != nil && Config.Server.Mode == "debug" {
		logger.Info("Config.Server: %+v", Config.Server)
		// logger.Info("Config.Data.EnableWebhookAPI: %+v", Config.Data.EnableWebhookAPI)
	}
	return Config
}
