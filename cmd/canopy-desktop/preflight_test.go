package main

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

// TestPreflightSPAAcceptsSPAServingBackend proves the happy path: a canopyd
// built with -tags embedui answers GET / with 200 + text/html and the
// preflight passes.
func TestPreflightSPAAcceptsSPAServingBackend(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		_, _ = w.Write([]byte("<!doctype html><html><body>canopy</body></html>"))
	}))
	t.Cleanup(server.Close)

	addr := strings.TrimPrefix(server.URL, "http://")
	if err := PreflightSPA(context.Background(), addr); err != nil {
		t.Fatalf("PreflightSPA(200 text/html) = %v, want nil", err)
	}
}

// TestPreflightSPARejectsAPIOnlyBackend pins the DF-HERMES-CANOPY-102 defect:
// an API-only canopyd (no -tags embedui) answers GET / with the API's 404
// text/plain, and the preflight must refuse it with an actionable message
// naming the embedui build instead of letting the window open on a 404.
func TestPreflightSPARejectsAPIOnlyBackend(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.Error(w, "not found", http.StatusNotFound) // 404, text/plain
	}))
	t.Cleanup(server.Close)

	addr := strings.TrimPrefix(server.URL, "http://")
	err := PreflightSPA(context.Background(), addr)
	if err == nil {
		t.Fatal("PreflightSPA(404 text/plain) = nil, want error")
	}
	for _, want := range []string{"404", "text/plain", "-tags embedui", "make build-ui"} {
		if !strings.Contains(err.Error(), want) {
			t.Errorf("error %q does not contain %q", err.Error(), want)
		}
	}
}

// TestPreflightSPARejectsWrongContentType covers the 200-but-not-HTML arm:
// a JSON endpoint on / must not pass (status AND content type are required).
func TestPreflightSPARejectsWrongContentType(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{"ok":true}`))
	}))
	t.Cleanup(server.Close)

	addr := strings.TrimPrefix(server.URL, "http://")
	err := PreflightSPA(context.Background(), addr)
	if err == nil {
		t.Fatal("PreflightSPA(200 application/json) = nil, want error")
	}
	if !strings.Contains(err.Error(), "application/json") || !strings.Contains(err.Error(), "-tags embedui") {
		t.Errorf("error %q does not name the content type and the fix", err.Error())
	}
}

// TestPreflightSPARejectsUnreachableBackend covers the connection-refused arm:
// a dead/absent backend must produce an actionable error, not a panic.
func TestPreflightSPARejectsUnreachableBackend(t *testing.T) {
	// Nothing listens on 127.0.0.1:1 (tcpmux) in practice.
	err := PreflightSPA(context.Background(), "127.0.0.1:1")
	if err == nil {
		t.Fatal("PreflightSPA(unreachable) = nil, want error")
	}
	if !strings.Contains(err.Error(), "did not answer GET /") {
		t.Errorf("error %q does not name the unreachable backend", err.Error())
	}
}
