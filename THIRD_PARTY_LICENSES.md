# Third-party licenses

The **flutter-quality** plugin bundles no third-party source code. At runtime, `bin/flutter-quality`
installs and invokes the package below directly from [pub.dev](https://pub.dev) (via
`dart pub global activate`), so the package — and its own license — is delivered to the end user by
pub.dev rather than redistributed by this repository. It is listed here for attribution and clarity.

## splendid_code_quality

- **What it's used for:** the analyzer that computes the cyclomatic, cognitive, Halstead, inheritance,
  and LOC metrics this plugin reports.
- **Author:** Splendid Endeavors
- **Package:** https://pub.dev/packages/splendid_code_quality
- **Source:** https://github.com/Toglefritz/splendid_code_quality
- **License:** MIT

```
MIT License

Copyright (c) 2025 Splendid Endeavors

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
