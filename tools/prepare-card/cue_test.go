package main

import (
	"os"
	"path/filepath"
	"testing"
)

// cartOf prepares a one-track disc whose header carries product and returns the RAM cart byte of its boot header.
func cartOf(t *testing.T, product, ramcartDB string) int {
	t.Helper()
	dir := t.TempDir()
	sec := make([]byte, 2352)
	copy(sec[16:], "SEGA SEGASATURN ")
	copy(sec[16+0x20:], product+"          ")
	writeFile(t, filepath.Join(dir, "t.bin"), sec)
	cue := filepath.Join(dir, "t.cue")
	writeFile(t, cue, []byte("FILE \"t.bin\" BINARY\n  TRACK 01 MODE1/2352\n    INDEX 01 00:00:00\n"))
	trk, _, files, err := parseCue(cue)
	if err != nil {
		t.Fatal(err)
	}
	hdr, _, cart, err := bootHeader(trk, files, ramcartDB)
	if err != nil {
		t.Fatal(err)
	}
	if int(hdr[256]) != cart {
		t.Fatalf("header byte %d, cart %d", hdr[256], cart)
	}
	return cart
}

func TestRamcartBuiltin(t *testing.T) {
	for _, c := range []struct {
		product string
		cart    int
	}{{"T-1515G", 3}, {"T-1516G", 3}, {"T-3108G", 2}, {"T-1227G", 3}, {"GS-9001", 0}} {
		if got := cartOf(t, c.product, ""); got != c.cart {
			t.Errorf("%s: cart %d, want %d", c.product, got, c.cart)
		}
	}
}

func TestRamcartFile(t *testing.T) {
	db := filepath.Join(t.TempDir(), "db.txt")
	writeFile(t, db, []byte("T-1515G 1M # override\n"))
	if got := cartOf(t, "T-1515G", db); got != 2 {
		t.Errorf("--ramcart-db file: cart %d, want 2", got)
	}
	if got := cartOf(t, "T-1227G", db); got != 0 {
		t.Errorf("--ramcart-db file without the disc: cart %d, want 0", got)
	}
	missing := filepath.Join(t.TempDir(), "none.txt")
	if _, err := os.Stat(missing); err == nil {
		t.Fatal("missing file exists")
	}
	if got := cartOf(t, "T-1515G", missing); got != 0 {
		t.Errorf("missing --ramcart-db file: cart %d, want 0", got)
	}
}
