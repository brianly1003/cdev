// Package claude implements the Claude CLI process manager.
package claude

import (
	"bufio"
	"errors"
	"fmt"
	"io"
)

// scanLines reads newline-delimited output, dropping any line longer than
// maxLineBytes instead of aborting the scan. Aborting would stop draining the
// pipe and can block cmd.Wait() on a full pipe. Refs CDEV-003.
//
// Uses bufio.Reader rather than bufio.Scanner deliberately: on
// bufio.ErrTooLong a Scanner is dead, and recreating it emits the remainder of
// the oversized line as a spurious line (verified: a 11MB line yields a 1MB
// fragment). ReadLine's isPrefix lets us resync at the real newline instead.
func scanLines(r io.Reader, onLine func(string)) error {
	const maxLineBytes = 10 * 1024 * 1024
	br := bufio.NewReaderSize(r, 64*1024)
	var buf []byte
	oversized := false
	for {
		chunk, isPrefix, err := br.ReadLine()
		if err != nil {
			if errors.Is(err, io.EOF) {
				return nil
			}
			return fmt.Errorf("reading output: %w", err)
		}
		// Fast path: the common case is a whole line in one ReadLine call
		// (chunk is capped by the reader's buffer size, always under
		// maxLineBytes, so it can never trip the oversized check below).
		// Skip the buffer-and-append round trip and copy directly from
		// chunk, matching bufio.Scanner.Text()'s single allocation instead
		// of two. Excludes the tail chunk of an oversized line (oversized
		// stays false only while accumulating a normal line).
		if !oversized && len(buf) == 0 && !isPrefix {
			onLine(string(chunk))
			continue
		}
		if !oversized {
			if len(buf)+len(chunk) > maxLineBytes {
				oversized, buf = true, nil
			} else {
				buf = append(buf, chunk...)
			}
		}
		if isPrefix {
			continue // more of this line still to come
		}
		if oversized {
			oversized, buf = false, nil // drop it; resynced at the newline
			continue
		}
		onLine(string(buf))
		buf = nil
	}
}
