# OpenXMBUI Sans

A derived version of [M PLUS 1](https://github.com/coz-m/MPLUS_FONTS), licensed under the SIL Open Font License 1.1 (see `OFL.txt`). The original has no Reserved Font Name.

- Source: `ofl/mplus1/MPLUS1[wght].ttf` of [google/fonts](https://github.com/google/fonts), version 1.100, SHA-256 `32dab296a06c3e87841ecd2bc9912434a964ad541e22ea19f764969dae93fced`
- Changes: fixed at weight 490, enlarged by 6.3%, adjusted spacing and line metrics, shorter arms on `t` and `f`, reduced to Latin characters without layout features, renamed

To build it with [fontTools](https://github.com/fonttools/fonttools) 4.69.1:

```bash
python3 build_font.py "MPLUS1[wght].ttf" OpenXMBUISans.ttf
```
