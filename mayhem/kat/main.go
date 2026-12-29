// Command kat is a known-answer probe for mayhem/test.sh. It is linked dynamically (the cgo stub
// below) so the gate's exit(0) sabotage shim can neuter it.
package main

/*
static int kat_dynamic_stub(void) { return 0; }
*/
import "C"

import (
	"fmt"
	"strings"

	"github.com/tdewolff/canvas"
)

func main() {
	_ = C.kat_dynamic_stub()

	p, err := canvas.ParseSVGPath("M10 10L20 10L20 20z")
	fmt.Println("path.string:", p.String(), err)
	b := canvas.MustParseSVGPath("M0 0H10V5z").Bounds()
	fmt.Printf("path.bounds: %g %g %g %g\n", b.X0, b.Y0, b.X1, b.Y1)

	sq1 := canvas.MustParseSVGPath("M0 0H10V10H0z")
	sq2 := canvas.MustParseSVGPath("M5 5H15V15H5z")
	fmt.Println("path.and:", sq1.And(sq2).String())
	fmt.Println("path.or:", sq1.Or(sq2).String())
	fmt.Println("path.not:", sq1.Not(sq2).String())

	c, err := canvas.ParseSVG(strings.NewReader(`<svg xmlns="http://www.w3.org/2000/svg" width="30mm" height="20mm" viewBox="0 0 30 20"><rect x="1" y="1" width="5" height="5"/></svg>`))
	if err != nil {
		fmt.Println("svg.error:", err)
	} else {
		w, h := c.Size()
		fmt.Printf("svg.size: %g %g\n", w, h)
	}

	lp, err := canvas.ParseLaTeX("x^2")
	if err != nil {
		fmt.Println("latex.error:", err)
	} else {
		fmt.Printf("latex.empty: %v\n", lp.Empty())
	}

	font, err := canvas.LoadFontFile("resources/DejaVuSerif.ttf", canvas.FontRegular)
	if err != nil {
		fmt.Println("font.error:", err)
	} else {
		face := font.Face(10.0, canvas.Black)
		fmt.Printf("font.name: %s\nfont.width: %.2f\n", font.Name(), face.TextWidth("Hello"))
	}
}
