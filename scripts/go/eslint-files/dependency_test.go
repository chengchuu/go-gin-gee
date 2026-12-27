package main

import (
	"slices"
	"testing"
)

func TestFileExclusionPreservesOrderAndDuplicates(t *testing.T) {
	files := []string{"b.js", "keep.ts", "a.js", "b.js"}
	got := remainingFiles(files, []string{"keep.ts"})
	if want := []string{"b.js", "a.js", "b.js"}; !slices.Equal(got, want) {
		t.Fatalf("got %v, want %v", got, want)
	}
}
