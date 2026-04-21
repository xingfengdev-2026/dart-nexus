//go:build tools

// tools.go keeps gomobile's dependencies in go.mod so that
// `go mod tidy` does not prune them.
package tools

import _ "golang.org/x/mobile/bind"
