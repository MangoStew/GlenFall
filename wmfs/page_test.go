package main

import "testing"

func TestWritten(t *testing.T) {
	on := uint64(1<<stVisible | 1<<stShowing)
	e := func(role, name string, kids ...*element) *element {
		return &element{role: role, name: name, state: on, kids: kids}
	}
	s := func(text string) *element { return e("static", text, e("inline text box", text)) }
	hidden := e("document web", "Other", s("other tab"))
	hidden.state = 1 << stVisible
	doc := e("document web", "Shop",
		e("heading", "Prices", s("Prices")),
		e("paragraph", "", s("Pears cost "), e("link", "five", s("five")), s(" euros.")),
		e("list", "", e("list item", "", s("one")), e("list item", "", s("two"))),
		e("table", "", e("table row", "", e("table cell", "", s("a")), e("table cell", "", s("b")))),
		e("entry", "Your name"), e("image", "a pear"))
	if got := shownPage(e("frame", "", e("panel", "", hidden), e("panel", "", doc))); got != doc {
		t.Fatal("the page in front wasn't found")
	}
	if got, want := written(doc), "Prices\nPears cost five euros.\none\ntwo\na\tb\nYour name\n"; got != want {
		t.Errorf("%q, not %q", got, want)
	}
}
