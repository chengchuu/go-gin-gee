package main

import (
	"flag"
	"log"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
)

// Examples:
// go -C scripts/go run ./batch-git-pull -path="/Users/Web/web"
// go -C scripts/go run ./batch-git-pull -path="C:\Web\web"
// path required
func main() {
	info := log.New(os.Stdout, "[INFO]  ", log.LstdFlags)
	errLog := log.New(os.Stderr, "[ERROR] ", log.LstdFlags)
	fatalLog := log.New(os.Stderr, "[FATAL] ", log.LstdFlags)
	info.Println("Git Pull ...")
	placeholder := "unknown"

	// https://gobyexample.com/command-line-flags
	projectPath := flag.String("path", placeholder, "folder of projects")
	runCommands := flag.String("commands", "git pull", "commands")
	flag.Parse()

	info.Println("projectPath:", *projectPath)
	info.Println("runCommands:", *runCommands)

	if *projectPath == placeholder {
		fatalLog.Fatal("path is required")
	}

	entries, err := os.ReadDir(*projectPath)
	if err != nil {
		fatalLog.Fatalf("read project directory: %v", err)
	}
	for _, entry := range entries {
		if !entry.IsDir() {
			continue
		}
		repoDir := filepath.Join(*projectPath, entry.Name())
		// Worktrees can have a .git file instead of a directory.
		if _, err := os.Lstat(filepath.Join(repoDir, ".git")); err != nil {
			if !os.IsNotExist(err) {
				errLog.Printf("checking repository: %v", err)
			}
			continue
		}
		info.Printf("found repo: %s", repoDir)
		remote, err := exec.Command("git", "-C", repoDir, "config", "--get", "remote.origin.url").Output()
		if err != nil || strings.TrimSpace(string(remote)) == "" {
			info.Printf("no remote found for %s\n-- Skipping --", repoDir)
			continue
		}

		var cmd *exec.Cmd
		if runtime.GOOS == "windows" {
			cmd = exec.Command("powershell", "-NoProfile", "-NonInteractive", "-Command", *runCommands)
		} else {
			cmd = exec.Command("/bin/sh", "-c", *runCommands)
		}
		cmd.Dir = repoDir
		result, err := cmd.CombinedOutput()
		if err != nil {
			errLog.Printf("error running commands in %s: %v", repoDir, err)
		}
		info.Printf("result:\n%s", result)
	}

	info.Println("Git Pull Done.")
}
