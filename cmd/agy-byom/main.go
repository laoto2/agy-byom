package main

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"io/fs"
	"net/http"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"strings"
	"syscall"
	"time"

	"agy-byom/internal/antigravity"
	"agy-byom/internal/config"
	byomplugin "agy-byom/internal/plugin"
	"agy-byom/internal/server"
	"agy-byom/internal/telemetry"
)

const version = "1.0.3"

func main() {
	if len(os.Args) < 2 {
		printUsage()
		os.Exit(0)
	}

	cmd := os.Args[1]
	args := os.Args[2:]

	var err error
	switch cmd {
	case "serve":
		err = cmdServe(args)
	case "sync-omp", "init":
		err = cmdSyncOMP(args)
	case "sync-antigravity":
		err = cmdSyncAntigravity(args)
	case "status":
		err = cmdStatus(args)
	case "doctor":
		err = cmdDoctor(args)
	case "install":
		err = cmdInstall(args)
	case "uninstall":
		err = cmdUninstall(args)
	case "install-plugin":
		err = cmdInstallPlugin(args)
	case "agy":
		err = cmdLaunchAgy(args)
	case "mcp":
		err = cmdMCP(args)
	case "hook":
		err = cmdHook(args)
	case "version", "-v", "--version":
		fmt.Printf("agy-byom v%s\n", version)
	case "help", "-h", "--help":
		printUsage()
	default:
		fmt.Fprintf(os.Stderr, "Lệnh không hợp lệ: %s\n\n", cmd)
		printUsage()
		os.Exit(2)
	}

	if err != nil {
		fmt.Fprintf(os.Stderr, "Lỗi: %v\n", err)
		os.Exit(1)
	}
}

func printUsage() {
	fmt.Printf(`agy-byom v%s — Gateway BYOM Cục Bộ & Studio Bảo Mật Đa Nền Tảng cho Antigravity

Cách dùng:
  agy-byom serve [--port 24180] [--config path]    Khởi chạy gateway cục bộ + giao diện Web UI
  agy-byom agy [--model byom/fast] [agy args...]   Mở phiên agy CLI cô lập qua agy-byom (giữ nguyên Google OAuth)
  agy-byom sync-omp [--omp-path path]              Nhập/cập nhật nhà cung cấp & model từ OMP models.yml
  agy-byom sync-antigravity [--remove]             Đồng bộ/gỡ cấu hình BYOM cho Antigravity (CLI, IDE, Desktop)
  agy-byom status                                  Xem trạng thái & chỉ số hoạt động trực tiếp của gateway
  agy-byom doctor                                  Kiểm tra kho bảo mật, đồng bộ Antigravity & thử kết nối upstream
  agy-byom install [--sync]                        Cài dịch vụ chạy nền (systemd / launchd / Windows Startup)
  agy-byom install-plugin [--source ./plugin]      Cài plugin Antigravity (BYOM Studio, MCP, Rules, Skill)
  agy-byom uninstall [--keep-settings] [--purge]   Gỡ dịch vụ (--purge xóa luôn kho cấu hình, số liệu & plugin)
  agy-byom mcp                                     Chạy máy chủ MCP stdio giám sát cho Antigravity
  agy-byom hook <session-start|pre-tool-use>       Chạy hook vòng đời Antigravity
`, version)
}

func cmdServe(args []string) error {
	fs := flag.NewFlagSet("serve", flag.ExitOnError)
	cfgPath := fs.String("config", "", "Path to config.json vault")
	portFlag := fs.Int("port", 0, "Override listen port on 127.0.0.1")
	_ = fs.Parse(args)

	store, err := config.NewStore(*cfgPath)
	if err != nil {
		return err
	}

	// First-run convenience: auto-import OMP models.yml if config vault does not exist yet
	if !store.Exists() {
		if imported, ierr := config.ImportOMPFile(""); ierr == nil && len(imported) > 0 {
			cfg := store.Get()
			if *portFlag > 0 {
				cfg.Server.Port = *portFlag
			}
			added, _, total := config.MergeOMPIntoConfig(&cfg, imported)
			if serr := store.Save(cfg); serr == nil {
				fmt.Printf("[agy-byom] Initialized vault (%s) from OMP: %d providers, %d models\n", store.Path(), added, total)
			}
		}
	}

	cfg := store.Get()
	if *portFlag > 0 {
		cfg.Server.Port = *portFlag
		if err := store.Save(cfg); err != nil {
			return fmt.Errorf("apply --port %d: %w", *portFlag, err)
		}
	}

	dataDir, err := config.DefaultDataDir()
	if err != nil {
		return err
	}
	tel := telemetry.NewStore(dataDir)
	srv := server.New(store, tel)

	addr := srv.ListenAddr()
	httpServer := &http.Server{
		Addr:              addr,
		Handler:           srv.Handler(),
		ReadHeaderTimeout: 15 * time.Second,
		ReadTimeout:       time.Duration(max(30, cfg.Server.ReadTimeoutSec)) * time.Second,
		// WriteTimeout=0 so long SSE streams (/api/v1/events & :streamGenerateContent) are never cut off.
		WriteTimeout: 0,
		IdleTimeout:  120 * time.Second,
	}

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	go func() {
		<-ctx.Done()
		shutCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		_ = httpServer.Shutdown(shutCtx)
		tel.Flush()
	}()

	fmt.Printf("agy-byom v%s đang lắng nghe tại http://%s\n", version, addr)
	fmt.Printf("  Giao diện Web UI : http://%s/ui/\n", addr)
	fmt.Printf("  Proxy Gemini     : http://%s/v1beta/models\n", addr)
	fmt.Printf("  Kho cấu hình     : %s\n", store.Path())

	if err := httpServer.ListenAndServe(); err != nil && err != http.ErrServerClosed {
		return err
	}
	return nil
}

func cmdSyncOMP(args []string) error {
	fs := flag.NewFlagSet("sync-omp", flag.ExitOnError)
	cfgPath := fs.String("config", "", "Path to config.json vault")
	ompPath := fs.String("omp-path", "", "Path to OMP models.yml (default ~/.omp/agent/models.yml)")
	_ = fs.Parse(args)

	store, err := config.NewStore(*cfgPath)
	if err != nil {
		return err
	}
	imported, err := config.ImportOMPFile(*ompPath)
	if err != nil {
		return err
	}
	cfg := store.Get()
	added, updated, total := config.MergeOMPIntoConfig(&cfg, imported)
	if err := store.Save(cfg); err != nil {
		return err
	}

	fmt.Printf("Synced from OMP into %s (0600):\n", store.Path())
	fmt.Printf("  Providers : +%d added, %d updated (%d models total)\n", added, updated, total)
	fmt.Printf("  Flash tier: %s\n", cfg.Routing.TierMap["flash"])
	fmt.Printf("  Pro tier  : %s\n", cfg.Routing.TierMap["pro"])
	fmt.Printf("  Multimodal: %s\n", cfg.Routing.MultimodalModel)
	fmt.Printf("  Background: %s (effort: %s)\n", cfg.Routing.BackgroundModel, cfg.Routing.BackgroundEffort)
	return nil
}

func cmdSyncAntigravity(args []string) error {
	fs := flag.NewFlagSet("sync-antigravity", flag.ExitOnError)
	cfgPath := fs.String("config", "", "Path to config.json vault")
	remove := fs.Bool("remove", false, "Remove agy-byom entries from settings.json")
	_ = fs.Parse(args)

	store, err := config.NewStore(*cfgPath)
	if err != nil {
		return err
	}
	cfg := store.Get()
	var st antigravity.SyncStatus
	if *remove {
		st, err = antigravity.RemoveSync(cfg)
		if err != nil {
			return err
		}
		fmt.Printf("Đã gỡ bỏ các model agy-byom khỏi %s (Google OAuth giữ nguyên).\n", st.SettingsPath)
		return nil
	}
	st, err = antigravity.ApplySync(cfg)
	if err != nil {
		return err
	}
	fmt.Printf("Đã đồng bộ %d model vào %s (đã sao lưu bản gốc, Google OAuth giữ nguyên):\n", len(st.SyncedKeys), st.SettingsPath)
	for _, k := range st.SyncedKeys {
		fmt.Printf("  - %s\n", k)
	}
	return nil
}

func cmdStatus(args []string) error {
	fs := flag.NewFlagSet("status", flag.ExitOnError)
	cfgPath := fs.String("config", "", "Path to config.json vault")
	_ = fs.Parse(args)

	store, err := config.NewStore(*cfgPath)
	if err != nil {
		return err
	}
	base := antigravity.EndpointBase(store.Get())
	client := &http.Client{Timeout: 3 * time.Second}
	resp, err := client.Get(base + "/api/v1/overview")
	if err != nil {
		return fmt.Errorf("gateway offline at %s (start with `agy-byom serve`): %w", base, err)
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, 1<<20))

	var ov map[string]any
	if err := json.Unmarshal(body, &ov); err != nil {
		return err
	}
	pretty, _ := json.MarshalIndent(map[string]any{
		"endpoint":    ov["endpoint"],
		"ui":          base + "/ui/",
		"uptimeSec":   ov["uptimeSec"],
		"inFlight":    ov["inFlight"],
		"health":      ov["health"],
		"antigravity": ov["antigravity"],
	}, "", "  ")
	fmt.Println(string(pretty))
	return nil
}

func cmdDoctor(args []string) error {
	fs := flag.NewFlagSet("doctor", flag.ExitOnError)
	cfgPath := fs.String("config", "", "Path to config.json vault")
	_ = fs.Parse(args)

	store, err := config.NewStore(*cfgPath)
	if err != nil {
		return err
	}
	cfg := store.Get()
	base := antigravity.EndpointBase(cfg)

	fmt.Println("Chẩn đoán hệ thống agy-byom")
	fmt.Println("===========================")
	fmt.Printf("[Kho cấu hình] %s (tồn tại=%v, nhà cung cấp=%d)\n", store.Path(), store.Exists(), len(cfg.Providers))
	if err := config.ValidateConfig(&cfg); err != nil {
		fmt.Printf("  ✗ Lỗi kiểm tra cấu hình: %v\n", err)
	} else {
		fmt.Println("  ✓ Kiểm tra bảo mật & SSRF đạt yêu cầu")
	}

	ompPath := config.DefaultOMPModelsPath()
	if _, err := os.Stat(ompPath); err == nil {
		fmt.Printf("[Nguồn OMP]    ✓ Tìm thấy %s\n", ompPath)
	} else {
		fmt.Printf("[Nguồn OMP]    - Không tìm thấy tại %s\n", ompPath)
	}

	st := antigravity.GetSyncStatus(cfg)
	fmt.Printf("[Antigravity]  %s (đồng bộ=%v, đã đồng bộ=%d, đang chờ=%d)\n", st.SettingsPath, st.InSync, len(st.SyncedKeys), len(st.PendingKeys))
	if st.IDE.Installed {
		fmt.Printf("[Antigravity IDE] %s (đồng bộ=%v)\n", st.IDE.SettingsPath, st.IDE.InSync)
		if st.IDE.Note != "" {
			fmt.Printf("  ! %s\n", st.IDE.Note)
		}
	} else {
		fmt.Println("[Antigravity IDE] - Không phát hiện (chỉ tích hợp CLI/App)")
	}

	client := &http.Client{Timeout: 3 * time.Second}
	if resp, err := client.Get(base + "/healthz"); err == nil {
		resp.Body.Close()
		fmt.Printf("[Gateway]      ✓ Đang chạy tại %s (Web UI: %s/ui/)\n", base, base)
		// Run live upstream probe via gateway if providers exist
		for _, p := range cfg.Providers {
			if !p.Enabled || len(p.Models) == 0 {
				continue
			}
			payload := fmt.Sprintf(`{"providerId":%q,"modelId":%q}`, p.ID, p.Models[0].ID)
			tClient := &http.Client{Timeout: 20 * time.Second}
			tResp, terr := tClient.Post(base+"/api/v1/providers/test", "application/json", strings.NewReader(payload))
			if terr != nil {
				fmt.Printf("  ✗ Kiểm tra %s/%s lỗi: %v\n", p.ID, p.Models[0].ID, terr)
				continue
			}
			var res map[string]any
			_ = json.NewDecoder(tResp.Body).Decode(&res)
			tResp.Body.Close()
			if ok, _ := res["ok"].(bool); ok {
				fmt.Printf("  ✓ Kiểm tra %s/%s OK (%vms)\n", p.ID, p.Models[0].ID, res["latencyMs"])
			} else {
				fmt.Printf("  ✗ Kiểm tra %s/%s THẤT BẠI: %v\n", p.ID, p.Models[0].ID, res["error"])
			}
		}
	} else {
		fmt.Printf("[Gateway]      - Đang tắt tại %s (khởi chạy bằng `agy-byom serve` hoặc `agy-byom install`)\n", base)
	}
	return nil
}

func cmdInstall(args []string) error {
	fs := flag.NewFlagSet("install", flag.ExitOnError)
	syncAgy := fs.Bool("sync", true, "Also install Antigravity desktop hook & sync customModelsConfig")
	_ = fs.Parse(args)

	store, err := config.NewStore("")
	if err == nil && !store.Exists() {
		if serr := store.Save(store.Get()); serr == nil {
			fmt.Printf("✓ Đã khởi tạo kho cấu hình 0600: %s\n", store.Path())
		}
	}

	msg, err := antigravity.InstallService("")
	if err != nil {
		return err
	}
	fmt.Println("✓", msg)

	if *syncAgy && store != nil {
		cfg := store.Get()
		if st, serr := antigravity.ApplySync(cfg); serr == nil {
			fmt.Printf("✓ Đã kích hoạt tích hợp Antigravity (%d model đã đồng bộ, %s)\n", len(st.SyncedKeys), st.SettingsPath)
		} else {
			fmt.Fprintf(os.Stderr, "! Lưu ý đồng bộ Antigravity: %v\n", serr)
		}
	}
	return nil
}

func cmdUninstall(args []string) error {
	fs := flag.NewFlagSet("uninstall", flag.ExitOnError)
	keep := fs.Bool("keep-settings", false, "Keep customModelsConfig in Antigravity settings.json")
	purge := fs.Bool("purge", false, "Delete vault config, telemetry data, and installed Antigravity plugin")
	_ = fs.Parse(args)

	msg, err := antigravity.UninstallService()
	if err != nil {
		return err
	}
	fmt.Println("✓", msg)

	if !*keep {
		if store, err := config.NewStore(""); err == nil {
			if st, rerr := antigravity.RemoveSync(store.Get()); rerr == nil {
				fmt.Printf("✓ Cleaned agy-byom entries from %s\n", st.SettingsPath)
			}
		}
	}

	if *purge {
		if cfgDir, err := config.DefaultConfigDir(); err == nil && cfgDir != "" {
			clean := filepath.Clean(cfgDir)
			if filepath.Base(clean) == "agy-byom" {
				_ = os.RemoveAll(clean)
				fmt.Printf("✓ Purged config & telemetry vault: %s\n", clean)
			} else {
				fmt.Fprintf(os.Stderr, "! Skipped unsafe --purge on non-agy-byom dir %q; remove files manually\n", clean)
			}
		}
		if home, err := os.UserHomeDir(); err == nil {
			plugDir := filepath.Join(home, ".gemini", "config", "plugins", "agy-byom")
			_ = os.RemoveAll(plugDir)
			fmt.Printf("✓ Removed Antigravity plugin: %s\n", plugDir)
		}
	}
	return nil
}

// cmdLaunchAgy launches an isolated `agy` CLI session routed through our local
// gateway without modifying global OAuth settings.
func cmdLaunchAgy(args []string) error {
	store, err := config.NewStore("")
	if err != nil {
		return err
	}
	base := antigravity.EndpointBase(store.Get())

	// Quick liveness check
	client := &http.Client{Timeout: 2 * time.Second}
	if resp, err := client.Get(base + "/healthz"); err != nil {
		return fmt.Errorf("agy-byom gateway is not running at %s — start it with `agy-byom serve` or `agy-byom install`", base)
	} else {
		resp.Body.Close()
	}

	agyBin, err := exec.LookPath("agy")
	if err != nil {
		return fmt.Errorf("`agy` CLI not found in PATH: %w", err)
	}

	hasModelFlag := false
	for _, a := range args {
		if a == "--model" || strings.HasPrefix(a, "--model=") {
			hasModelFlag = true
			break
		}
	}
	finalArgs := append([]string{}, args...)
	if !hasModelFlag {
		defModel := store.Get().Routing.DefaultModel
		if idx := strings.IndexByte(defModel, '/'); idx >= 0 {
			defModel = defModel[idx+1:]
		}
		if defModel != "" {
			finalArgs = append([]string{"--model", defModel}, finalArgs...)
		}
	}

	cmd := exec.Command(agyBin, finalArgs...)
	cmd.Stdin = os.Stdin
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	cmd.Env = append(os.Environ(),
		"GEMINI_API_KEY=agy-byom-local",
		"GOOGLE_GEMINI_BASE_URL="+base,
		"GEMINI_API_BASE_URL="+base,
		"AGY_BYOM_ACTIVE=1",
	)
	return cmd.Run()
}

func cmdInstallPlugin(args []string) error {
	fset := flag.NewFlagSet("install-plugin", flag.ExitOnError)
	srcDir := fset.String("source", "", "Path to agy-byom plugin directory (default: ./plugin if present, else the copy embedded in this binary)")
	_ = fset.Parse(args)

	home, err := os.UserHomeDir()
	if err != nil {
		return err
	}
	dstDir := filepath.Join(home, ".gemini", "config", "plugins", "agy-byom")

	// Source resolution: explicit --source > ./plugin (repo checkout) > embedded copy.
	src := *srcDir
	useEmbedded := false
	if src == "" {
		if _, err := os.Stat(filepath.Join("plugin", "plugin.json")); err == nil {
			src = "plugin"
		} else {
			useEmbedded = true
		}
	} else if _, err := os.Stat(filepath.Join(src, "plugin.json")); err != nil {
		return fmt.Errorf("plugin.json not found in %s", src)
	}

	if useEmbedded {
		// Best-effort cleanup: on Windows, a running sidecar process may hold
		// a CWD handle on dstDir even though individual files can be overwritten.
		_ = os.RemoveAll(dstDir)
		if err := extractEmbeddedPlugin(dstDir); err != nil {
			return err
		}
	} else {
		absSrc, err := filepath.Abs(src)
		if err != nil {
			return err
		}
		absDst, err := filepath.Abs(dstDir)
		if err != nil {
			return err
		}
		if absSrc == absDst {
			fmt.Printf("✓ Plugin Antigravity đã nằm sẵn tại:\n  %s\n", absDst)
			return nil
		}
		_ = os.RemoveAll(dstDir)
		if err := copyDir(src, dstDir); err != nil {
			return err
		}
	}
	// Migration: plugin <= 1.0.0 shipped a SessionStart hooks.json whose
	// injectSteps payload crashes the Antigravity IDE language server (2.5.x
	// proto scrubber panic). Remove any stale copy so old installs are safe.
	staleHooks := filepath.Join(dstDir, "hooks.json")
	if _, err := os.Stat(staleHooks); err == nil {
		if err := os.Remove(staleHooks); err == nil {
			fmt.Println("✓ Removed legacy SessionStart hook (crashes Antigravity IDE LS 2.5.x); status now lives in the Studio UI + MCP tools")
		}
	}
	patchInstalledPluginBinaryPaths(dstDir)
	fmt.Printf("✓ Đã cài plugin Antigravity (BYOM Studio, MCP, Rules, Skill) tại:\n  %s\n", dstDir)
	return nil
}

func resolveInstalledBinaryPath(home string) string {
	candidates := []string{
		filepath.Join(home, ".local", "bin", "agy-byom"),
		filepath.Join(home, ".local", "bin", "agy-byom.exe"),
	}
	if localApp := os.Getenv("LOCALAPPDATA"); localApp != "" {
		candidates = append([]string{filepath.Join(localApp, "agy-byom", "bin", "agy-byom.exe")}, candidates...)
	}
	if exe, err := os.Executable(); err == nil {
		candidates = append(candidates, exe)
	}
	for _, c := range candidates {
		if c == "" {
			continue
		}
		if info, err := os.Stat(c); err == nil && !info.IsDir() {
			return c
		}
	}
	return ""
}

func patchInstalledPluginBinaryPaths(dstDir string) {
	home, err := os.UserHomeDir()
	if err != nil {
		return
	}
	binPath := resolveInstalledBinaryPath(home)
	if binPath == "" {
		return
	}

	mcpPath := filepath.Join(dstDir, "mcp_config.json")
	if raw, err := os.ReadFile(mcpPath); err == nil {
		var doc map[string]any
		if json.Unmarshal(raw, &doc) == nil {
			if servers, ok := doc["mcpServers"].(map[string]any); ok {
				if srv, ok := servers["agy-byom-telemetry"].(map[string]any); ok {
					srv["command"] = binPath
					if out, err := json.MarshalIndent(doc, "", "  "); err == nil {
						_ = os.WriteFile(mcpPath, append(out, '\n'), 0o644)
					}
				}
			}
		}
	}

	// hooks.json is intentionally no longer shipped (IDE LS 2.5.x panics on
	// SessionStart injectSteps payloads). Nothing to patch here.
}

func copyDir(src, dst string) error {
	return filepath.WalkDir(src, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		rel, err := filepath.Rel(src, path)
		if err != nil {
			return err
		}
		target := filepath.Join(dst, rel)
		if d.IsDir() {
			return os.MkdirAll(target, 0o755)
		}
		data, err := os.ReadFile(path)
		if err != nil {
			return err
		}
		return os.WriteFile(target, data, 0o644)
	})
}

// extractEmbeddedPlugin writes the plugin copy embedded in this binary
// (internal/plugin/dist) to dstDir, so release-binary users get the full
// BYOM Studio plugin without cloning the repository.
func extractEmbeddedPlugin(dstDir string) error {
	return fs.WalkDir(byomplugin.Assets, "dist", func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		rel, err := filepath.Rel("dist", path)
		if err != nil {
			return err
		}
		target := filepath.Join(dstDir, rel)
		if d.IsDir() {
			return os.MkdirAll(target, 0o755)
		}
		data, err := byomplugin.Assets.ReadFile(path)
		if err != nil {
			return err
		}
		return os.WriteFile(target, data, 0o644)
	})
}

func cmdMCP(args []string) error {
	fs := flag.NewFlagSet("mcp", flag.ExitOnError)
	cfgPath := fs.String("config", "", "Path to config.json vault")
	_ = fs.Parse(args)

	store, err := config.NewStore(*cfgPath)
	if err != nil {
		return err
	}
	return antigravity.RunMCPServer(antigravity.EndpointBase(store.Get()))
}

func cmdHook(args []string) error {
	if len(args) == 0 {
		fmt.Println("{}")
		return nil
	}
	switch args[0] {
	case "session-start":
		store, err := config.NewStore("")
		if err != nil {
			fmt.Println("{}")
			return nil
		}
		antigravity.RunSessionStartHook(antigravity.EndpointBase(store.Get()))
	case "pre-tool-use":
		antigravity.RunPreToolUseHook()
	default:
		fmt.Println("{}")
	}
	return nil
}
