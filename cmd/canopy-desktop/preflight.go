package main

import (
	"context"
	"fmt"
	"net/http"
	"strings"
	"time"
)

// preflightTimeout bounds the single GET / probe against the supervised
// canopyd child. The child has already answered /health (StartBackend polls
// it), so five seconds is generous for the same listener to answer the root
// document.
const preflightTimeout = 5 * time.Second

// PreflightSPA proves the supervised canopyd is actually serving the embedded
// SPA before the shell opens its window on it.
//
// The desktop shell wraps an ordinary `canopyd serve` child (SPEC-FTR-06
// decision 3). canopyd only serves the web UI when it was built with
// `-tags embedui` (internal/webui/spa_embed.go): a canopyd built by a plain
// `make build` / `go build` is API-only and answers GET / with the API's 404
// (text/plain), so without this check the native window would open directly
// onto a 404 page that looks like a broken app. The preflight requires HTTP
// 200 AND a Content-Type beginning with text/html; anything else is refused
// with an actionable error that names the fix, and main() stops the backend
// and exits instead of opening the window.
func PreflightSPA(ctx context.Context, addr string) error {
	url := "http://" + addr + "/"
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return fmt.Errorf("preflight SPA: build request for %s: %w", url, err)
	}
	client := &http.Client{Timeout: preflightTimeout}
	resp, err := client.Do(req)
	if err != nil {
		return fmt.Errorf(
			"preflight SPA: the supervised canopyd at %s did not answer GET /: %v; "+
				"check that the canopyd binary is running and serving on this address",
			addr, err)
	}
	defer resp.Body.Close()

	contentType := strings.ToLower(strings.TrimSpace(resp.Header.Get("Content-Type")))
	if resp.StatusCode != http.StatusOK || !strings.HasPrefix(contentType, "text/html") {
		return fmt.Errorf(
			"the supervised canopyd is not serving the SPA (GET / -> %s %s); "+
				"build canopyd with -tags embedui (`make build-ui`) so the window "+
				"does not open on a 404",
			resp.Status, contentType)
	}
	return nil
}
