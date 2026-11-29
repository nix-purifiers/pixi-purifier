# SPDX-License-Identifier: MIT
{ pkgs, projection }:
pkgs.runCommandCC "pixi-native-ffi-consumers"
  {
    nativeBuildInputs = [
      pkgs.python3
      pkgs.jdk21
    ];
  }
  ''
    export HOME="$TMPDIR"
    export PYTHONPATH=${projection}
    filename=$(python -c 'import purifier_native; print(purifier_native.LIBRARIES["bzip2"])')
    include=$(python -c 'import json,sys; print(json.load(open(sys.argv[1]))["includeDirectories"][0])' ${projection.catalog})
    cat > consumer.c <<'C'
    #include <assert.h>
    #include <string.h>
    #include <bzlib.h>
    int main(void)
    {
        assert(strncmp(BZ2_bzlibVersion(), "1.0.8,", 6) == 0);
    }
    C
    "$CC" -I"$include" consumer.c "$filename" -Wl,-rpath,"$(dirname "$filename")" -o consumer
    ./consumer
    python - ${projection.catalog} <<'PY'
    import ctypes
    import hashlib
    import json
    import sys
    from pathlib import Path
    from purifier_native import load

    catalog = json.loads(Path(sys.argv[1]).read_text())
    library = Path(catalog["libraries"]["bzip2"]).resolve()
    ownership = json.loads(Path(catalog["targets"]["bzip2"]["ownershipReceipt"]).read_text())
    file = ownership["targets"]["bzip2"]["lib/libbz2.so"]
    assert library == Path(catalog["prefix"]).resolve() / file["resolved"]
    assert hashlib.sha256(library.read_bytes()).hexdigest() == file["sha256"]
    bzip2 = load("bzip2")
    bzip2.BZ2_bzlibVersion.restype = ctypes.c_char_p
    assert bzip2.BZ2_bzlibVersion().startswith(b"1.0.8,")
    assert str(library) in Path("/proc/self/maps").read_text()
    PY
    cp ${./NativeBzip2.java} NativeBzip2.java
    java --enable-preview --source 21 --enable-native-access=ALL-UNNAMED NativeBzip2.java "$filename"
    touch "$out"
  ''
