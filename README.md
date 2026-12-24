# Arma 3 binarize patch

Makes `binarize_x64.exe` from Arma 3 Tools much faster on detailed models, with
the same output. This repository holds only the patch. You apply it to your own
copy of the tools.

You need Arma 3 Tools (`binarize_x64.exe` 2.21.152929), [NASM](https://nasm.us)
and Python 3.

## Linux

```sh
make
```

If your tools are not in the default Steam folder, use
`make ARMA3_TOOLS="/path/to/Arma 3 Tools"`. Then, in your mod's folder:

```sh
HEMTT_BI_TOOLS="/path/to/this/repo/build/arma3tools" hemtt build
```

## Windows

```sh
nasm -f bin -i src/ -o patch.bin src/binarize_patch.asm
python tools/patch_pe.py "C:\path\to\Arma 3 Tools\Binarize\binarize_x64.exe" patch.bin binarize_x64.exe
```

Back up the original in `Arma 3 Tools\Binarize`, then put the new
`binarize_x64.exe` in its place. HEMTT picks it up by itself. Steam restores the
original when it updates or verifies the tools.
