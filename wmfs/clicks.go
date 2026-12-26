package main

import (
	"fmt"
	"strings"
	"sync"
	"time"
)

// clicks are the last clicks of the mouse that came from here, for one who
// wonders whether it was the agent.
type clicks struct {
	mu sync.Mutex
	l  []string
}

func (c *clicks) add(w Win, what, why string) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if len(c.l) >= 200 {
		c.l = c.l[1:]
	}
	c.l = append(c.l, fmt.Sprintf("%s %s in %s %q by %s\n", time.Now().Format("2006-01-02 15:04:05"), what, w.App, w.Title, why))
}

func (c *clicks) read() (string, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if len(c.l) == 0 {
		return "no click since wmfs started\n", nil
	}
	return strings.Join(c.l, ""), nil
}
