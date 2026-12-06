# Third-Party Licenses & Attributions

Folio incorporates and builds upon the following open-source projects. We are grateful to their authors and contributors.

---

## 1. Tinta

- **Repository:** https://github.com/oipoistar/tinta
- **License:** MIT License
- **Used in Folio:**
  - C++ Markdown AST, extensions, YAML frontmatter, footnotes, XML, and JSON parsers (`Sources/CTintaCore/vendor/src/markdown.cpp`, `frontmatter.cpp`, `yaml.cpp`, `footnotes.cpp`, `xml.cpp`, `json.cpp`, and headers under `Sources/CTintaCore/vendor/include/`)
  - Native Mermaid diagram layout engines (`Sources/CTintaCore/vendor/src/mermaid*.cpp`)
  - LaTeX math parser & macro definitions (`Sources/CTintaCore/vendor/src/math_parser.cpp`, `math_macros.cpp`, and headers)
  - Handcrafted theme CSS definitions (`Resources/themes/*.css`)

```text
MIT License

Copyright (c) Tinta Contributors (https://github.com/oipoistar/tinta)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

---

## 2. MD4C (Markdown for C)

- **Repository:** https://github.com/mity/md4c
- **License:** MIT License
- **Used in Folio:** CommonMark / GFM C parser vendored at `Sources/CTintaCore/vendor/md4c/`

```text
MD4C: Markdown parser for C
(http://github.com/mity/md4c)

Copyright (c) 2016-2024 Martin Mitáš

Permission is hereby granted, free of charge, to any person obtaining a
copy of this software and associated documentation files (the "Software"),
to deal in the Software without restriction, including without limitation
the rights to use, copy, modify, merge, publish, distribute, sublicense,
and/or sell copies of the Software, and to permit persons to whom the
Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS
IN THE SOFTWARE.
```
