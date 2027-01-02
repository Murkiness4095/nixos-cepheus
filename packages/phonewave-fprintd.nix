{
  coreutils,
  denial,
  fprintd,
  libfprint,
  phonewave-qseecom,
  pkg-config,
  python3,
  rustPlatform,
  systemd,
  wayland,
  wayland-protocols,
  wayland-scanner,
}:
let
  uff = phonewave-qseecom.src + "/uff";
  driver = uff + "/libfprint";
  helper = rustPlatform.buildRustPackage {
    pname = "phonewave-fingerprint-helper";
    inherit (phonewave-qseecom) version;
    src = uff;
    sourceRoot = "uff/helper";
    cargoLock.lockFile = uff + "/helper/Cargo.lock";
    env.RUST_TEST_THREADS = "1";

    nativeBuildInputs = [
      pkg-config
      wayland-scanner
    ];
    buildInputs = [ wayland ];

    postPatch = ''
      substituteInPlace src/main.rs \
        --replace-fail 'Path::new("/usr/bin/deniald")' 'Path::new("${denial}/libexec/deniald")' \
        --replace-fail 'Command::new("loginctl")' 'Command::new("${systemd}/bin/loginctl")' \
        --replace-fail '"/usr/lib/phonewave-fingerprint"' '"/run/phonewave-fingerprint/bin"' \
        --replace-fail '"/usr/bin:/bin"' '"${coreutils}/bin"'
    '';

    postBuild = ''
      for spec in \
        ${uff}/protocol/denial-fingerprint-v1.xml \
        ${wayland-protocols}/share/wayland-protocols/stable/linux-dmabuf/linux-dmabuf-v1.xml; do
        base=$(basename "$spec" -v1.xml)
        wayland-scanner client-header "$spec" "$base-client-protocol.h"
        wayland-scanner private-code "$spec" "$base-protocol.c"
      done
      "$CC" -std=gnu11 -Wall -Wextra -Werror -O2 -I. -I${uff}/include \
        ${uff}/uff-denial-presentation.c ./*-protocol.c \
        $(pkg-config --cflags --libs wayland-client) -o presentation
    '';

    postInstall = ''
      mv "$out/bin/phonewave-fingerprint-helper" "$out/bin/helper"
      install -Dm755 -t "$out/bin" presentation
    '';
  };
  libfprintUff = libfprint.overrideAttrs (old: {
    pname = "libfprint-phonewave";
    env = (old.env or { }) // { MESON_TESTTHREADS = "2"; };
    patches = (old.patches or [ ]) ++ [
      (driver + "/0001-fix-tests-without-introspection.patch")
      (driver + "/0002-platform-device-discovery.patch")
      (driver + "/0003-build-uff-driver.patch")
      (driver + "/0004-allow-close-while-suspended.patch")
    ];
    postPatch = (old.postPatch or "") + ''
      cp ${driver}/uff.c libfprint/drivers/uff.c
      cp ${driver}/test-uff-suspend.c tests/test-uff-suspend.c
      substituteInPlace tests/test-uff-suspend.c \
        --replace-fail '#!/usr/bin/python3' '#!${python3}/bin/python3'
      substituteInPlace libfprint/drivers/uff.c \
        --replace-fail '"/usr/lib/phonewave-fingerprint/helper"' '"${helper}/bin/helper"'
    '';
  });
in
(fprintd.override { libfprint = libfprintUff; }).overrideAttrs (_: {
  passthru = {
    inherit helper libfprintUff;
  };
})
