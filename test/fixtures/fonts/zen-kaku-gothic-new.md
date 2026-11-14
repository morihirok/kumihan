# Zen Kaku Gothic New test fixture

`zen-kaku-gothic-new-subset.ttf` is a subset of Zen Kaku Gothic New Regular
from [Google Fonts](https://github.com/google/fonts/tree/main/ofl/zenkakugothicnew).
The source TTF has SHA-256
`b840cd07a67d89cacca44249ae49aa99ee7640eb5ce623be8d8983d6aabac801`.
The adjacent OFL file contains the copyright and license.

Regenerate the fixture with fontTools 4.60.2:

```sh
pyftsubset ZenKakuGothicNew-Regular.ttf --unicodes=U+0020,U+002E,U+0031-0033,U+004E,U+006F,U+66F8,U+6C42,U+8ACB --output-file=test/fixtures/fonts/zen-kaku-gothic-new-subset.ttf
```

This fixture exercises outline embedding and Japanese text. The smaller
`minimal.ttf` fixture is used for table and metrics tests.
