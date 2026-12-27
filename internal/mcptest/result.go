// Package mcptest provides shared assertions for MCP contract tests.
package mcptest

import (
	"bytes"
	"encoding/json"
	"reflect"
	"testing"

	"github.com/modelcontextprotocol/go-sdk/mcp"
)

// CheckResult verifies that both representations carry the same JSON document
// and returns the original text bytes for further contract checks.
func CheckResult(t testing.TB, result *mcp.CallToolResult) []byte {
	t.Helper()
	if len(result.Content) != 1 {
		t.Fatalf("expected one JSON text block, got %v", result.Content)
	}
	text, ok := result.Content[0].(*mcp.TextContent)
	if !ok {
		t.Fatalf("expected text content, got %T", result.Content[0])
	}
	raw := []byte(text.Text)
	if !json.Valid(raw) {
		t.Fatal("invalid JSON text content")
	}
	decoder := json.NewDecoder(bytes.NewReader(raw))
	decoder.UseNumber() // Match the SDK's lossless decoding of StructuredContent.
	var document any
	if err := decoder.Decode(&document); err != nil {
		t.Fatal(err)
	}
	if !reflect.DeepEqual(document, result.StructuredContent) {
		t.Fatal("text and structured result differ")
	}
	return raw
}
