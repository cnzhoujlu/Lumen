# Third-Party Notices

## Sensitive-lexicon

The CloudBase lumen_banned_words table is populated from:
https://github.com/konsheng/Sensitive-lexicon

License: MIT
Copyright (c) 2024~2099 Konsheng

The app ships a small fallback subset; the full list is stored and validated
server-side in CloudBase SQL. The MIT permission notice is reproduced below.

MIT License

Copyright (c) 2024~2099 Konsheng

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

## qrcode-generator

Deskpad's Windows companion displays pairing QR codes using:
https://github.com/kazuhikoarase/qrcode-generator

License: MIT
Copyright (c) 2009 Kazuhiko Arase

The MIT permission notice is reproduced below.

MIT License

Copyright (c) 2009 Kazuhiko Arase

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
## ECDICT

The bundled English-Chinese dictionary is derived from ECDICT:
https://github.com/skywind3000/ECDICT

Copyright (c) 2025 Linwei. Licensed under the MIT License.
The full license text is stored at `Lumen/Resources/ECDICT-LICENSE.txt`.

The app opens the bundled read-only SQLite database and uses the CSV schema
documented by the project: `word`, `phonetic`, `definition`, `translation`,
`pos`, `collins`, `oxford`, `tag`, `bnc`, `frq`, `exchange`, `detail`,
`audio`. Initial lookup is case-insensitive on `word`; fallback lookup uses
the normalized `sw` index (strip non-alphanumeric characters and lowercase).
