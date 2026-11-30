package db

import (
	"testing"

	"github.com/pressly/goose/v3"
)

func TestEmbeddedMigrationsCanBeCollected(t *testing.T) {
	goose.SetBaseFS(embedMigrations)
	t.Cleanup(func() { goose.SetBaseFS(nil) })
	migrations, err := goose.CollectMigrations("migrations", 0, goose.MaxVersion)
	if err != nil {
		t.Fatal(err)
	}
	if len(migrations) == 0 {
		t.Fatal("no embedded database migrations found")
	}
}
