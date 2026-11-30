package auth

import (
	"net/http/httptest"
	"testing"

	"github.com/asomervell/probably/internal/config"
	"github.com/asomervell/probably/internal/db"
)

func TestSetupAuthbossRejectsUnsafeSessionSecretBeforeDatabaseAccess(t *testing.T) {
	for _, secret := range []string{"", "short", "change-me-in-production-32-chars!!", "op://Probably/App/SESSION_SECRET"} {
		ab, store, err := SetupAuthboss(&config.Config{SessionSecret: secret}, nil)
		if err == nil || ab != nil || store != nil {
			t.Fatal("unsafe session secret must fail before creating a cookie store")
		}
	}
}

func TestConfiguredSessionCookieRoundTripAndForgeryRejection(t *testing.T) {
	cfg := &config.Config{
		SessionSecret: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
		Environment:   "development",
		BaseURL:       "http://localhost:8080",
	}
	_, store, err := SetupAuthboss(cfg, &db.DB{})
	if err != nil {
		t.Fatal(err)
	}
	req := httptest.NewRequest("GET", cfg.BaseURL, nil)
	session, err := store.Get(req, "probably_session")
	if err != nil {
		t.Fatal(err)
	}
	session.Values["uid"] = "fixture@example.test"
	response := httptest.NewRecorder()
	if err := session.Save(req, response); err != nil {
		t.Fatal(err)
	}
	cookie := response.Result().Cookies()[0]
	authenticated := httptest.NewRequest("GET", cfg.BaseURL, nil)
	authenticated.AddCookie(cookie)
	decoded, err := store.Get(authenticated, "probably_session")
	if err != nil || decoded.Values["uid"] != "fixture@example.test" {
		t.Fatalf("legitimate configured session did not round-trip: %v", err)
	}
	// A cookie signed by another installation must not authenticate here.
	other := *cfg
	other.SessionSecret = "abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789"
	_, otherStore, err := SetupAuthboss(&other, &db.DB{})
	if err != nil {
		t.Fatal(err)
	}
	otherRequest := httptest.NewRequest("GET", cfg.BaseURL, nil)
	otherRequest.AddCookie(cookie)
	if _, err := otherStore.Get(otherRequest, "probably_session"); err == nil {
		t.Fatal("cookie signed with a different secret was accepted")
	}
	cookie.Value = "forged-session"
	forged := httptest.NewRequest("GET", cfg.BaseURL, nil)
	forged.AddCookie(cookie)
	if _, err := store.Get(forged, "probably_session"); err == nil {
		t.Fatal("forged session cookie was accepted")
	}
}
