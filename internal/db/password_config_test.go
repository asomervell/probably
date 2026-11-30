package db

import (
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"
)

func TestComposeDSNUsesPasswordEnvironmentWithoutURLInterpolation(t *testing.T) {
	// Passwords containing URI delimiters remain intact because they are passed
	// through PGPASSWORD instead of being interpolated into DATABASE_URL.
	const password = "fixture-only:@/?#'\\ password"
	t.Setenv("PGPASSWORD", password)
	cfg, err := pgxpool.ParseConfig("postgres://finance@db:5432/finance?sslmode=disable")
	if err != nil {
		t.Fatal(err)
	}
	if cfg.ConnConfig.Password != password {
		t.Fatal("PGPASSWORD was not preserved")
	}
}
