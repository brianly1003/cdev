package claude

import (
	"strings"
	"testing"
)

// TestStreamOutputSkipsOverlongLine verifies that a line exceeding the
// scanner buffer is dropped instead of aborting the scan (CDEV-003).
func TestStreamOutputSkipsOverlongLine(t *testing.T) {
	huge := strings.Repeat("x", 11*1024*1024)
	input := "{\"type\":\"first\"}\n" + huge + "\n{\"type\":\"third\"}\n"

	var got []string
	err := scanLines(strings.NewReader(input), func(line string) {
		got = append(got, line)
	})
	if err != nil {
		t.Fatalf("scanLines returned error: %v", err)
	}
	// The oversized line is dropped; the line AFTER it must still arrive.
	if len(got) != 2 {
		t.Fatalf("got %d lines, want 2: %#v", len(got), got)
	}
	if !strings.Contains(got[1], "third") {
		t.Errorf("line after the oversized one was lost: %#v", got)
	}
}

// TestStreamOutputKeepsLongLineUnderLimit is the regression guard for the
// naive fix (recreating bufio.Scanner on ErrTooLong), which corrupts a line
// under the cap but over the read buffer by leaking a fragment.
func TestStreamOutputKeepsLongLineUnderLimit(t *testing.T) {
	// 2MB: over the read buffer, under the 10MB cap. Must survive intact.
	long := strings.Repeat("y", 2*1024*1024)
	var got []string
	if err := scanLines(strings.NewReader(long+"\nz\n"), func(l string) {
		got = append(got, l)
	}); err != nil {
		t.Fatal(err)
	}
	if len(got) != 2 || len(got[0]) != 2*1024*1024 || got[1] != "z" {
		t.Fatalf("got %d lines, first len %d", len(got), len(got[0]))
	}
}
