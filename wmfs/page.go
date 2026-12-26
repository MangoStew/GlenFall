package main

import (
	"errors"
	"regexp"
	"strings"
	"time"
)

// win/N/page: what is written on a browser's page, by the same way as the
// elements. Nothing is selected or copied for it, and the focus stays.

var (
	document = regexp.MustCompile(`^document`)
	// what goes on in the line it is in
	inline = regexp.MustCompile(`^(static|text leaf|text|link|label|emphasis|strong|code|subscript|superscript|mark|abbreviation|image|push button|button|toggle button|check box|radio button|inline text box|insertion|deletion|time)$`)
	cell   = regexp.MustCompile(`^(table )?(cell|column header|row header|table cell)$|header$`)
)

func (d *desk) page(w Win) (string, error) {
	r := &reading{most: 20000, end: time.Now().Add(2 * maxReading), words: true}
	top, err := d.elem.tree(w, r)
	if err != nil {
		return "", err
	}
	doc := shownPage(top)
	if doc == nil {
		return "", errors.New("no page that its program tells: is it a browser, started with --force-renderer-accessibility?")
	}
	s := written(doc)
	if r.more {
		s += "... there is more: too much, or the program is slow\n"
	}
	return s, nil
}

// shownPage is the page of the tab in front; the others' aren't visible.
func shownPage(e *element) *element {
	if e == nil || e.lost || !e.is(stVisible) {
		return nil
	}
	if document.MatchString(e.role) && e.is(stShowing) {
		return e
	}
	for _, k := range e.kids {
		if f := shownPage(k); f != nil {
			return f
		}
	}
	return nil
}

// written is the text in e: a line for each paragraph, heading, list item, row.
func written(e *element) string {
	var b strings.Builder
	line := func() {
		if s := b.String(); s != "" && !strings.HasSuffix(s, "\n") {
			b.WriteString("\n")
		}
	}
	var walk func(e *element) bool // was there text?
	walk = func(e *element) bool {
		if e == nil || e.lost || !e.is(stVisible) || e.role == "inline text box" {
			return false
		}
		in, one := inline.MatchString(e.role), cell.MatchString(e.role)
		if !in && !one {
			line()
		}
		any := false
		for _, k := range e.kids {
			any = walk(k) || any
		}
		if !any && strings.TrimSpace(e.name) != "" && e.role != "image" && (in || control.MatchString(e.role)) {
			b.WriteString(e.name)
			any = true
		}
		if one && any {
			b.WriteString("\t")
		}
		if !in && !one {
			line()
		}
		return any
	}
	for _, k := range e.kids {
		walk(k)
	}
	line()
	var out strings.Builder
	for l := range strings.Lines(b.String()) {
		if l = strings.TrimSpace(strings.ReplaceAll(l, "\u00a0", " ")); l != "" {
			out.WriteString(l + "\n")
		}
	}
	return out.String()
}
