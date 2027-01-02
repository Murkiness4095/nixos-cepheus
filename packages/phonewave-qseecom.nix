{
  fetchFromGitHub,
  lib,
  pam,
  stdenv,
}:
let
  phonewave = fetchFromGitHub {
    owner = "Murkiness4095";
    repo = "phonewave";
    rev = "b55764ec2148156cb02745119d6d20ec428e2d43";
    hash = "sha256-TIzDu7rfWTPUjMQQMjjGzqj1F+7Z7gIlJj/w+ZU5wj4=";
  };
  minkipc = fetchFromGitHub {
    owner = "qualcomm";
    repo = "minkipc";
    rev = "6ab4aedfbbacd366f0e064c1c72b09ad54b31761";
    hash = "sha256-LjKJXbsjfaKnUJ4uYsIgf0dvppkLUy2F3dYmz1Pygu4=";
  };
in
stdenv.mkDerivation {
  pname = "phonewave-qseecom";
  version = "0-unstable-2026-12-21";
  src = phonewave + "/services/fingerprint";
  patches = [ ./phonewave-qseecom-rpmb-overlay.patch ];

  env.NIX_CFLAGS_COMPILE = toString [
    "-I${minkipc}/listeners/libfsservice/fs"
    "-I${minkipc}/listeners/libfsservice/gpfs"
    "-I${minkipc}/listeners/libfsservice/cmn"
  ];

  postPatch = ''
    substituteInPlace gatekeeper/gatekeeper-worker.c \
      --replace-fail '"libpam.so.0"' '"${lib.getLib pam}/lib/libpam.so.0"'
  '';

  buildPhase = ''
    runHook preBuild
    flags=(-std=gnu11 -O2 -Wall -Wextra -Werror -Iuff/include)
    "$CC" "''${flags[@]}" \
      -DGATEKEEPER_PAM \
      '-DGATEKEEPER_STATE_DIRECTORY="/var/lib/qseecom-gatekeeper"' \
      gatekeeper/gatekeeper-worker.c gatekeeper/gatekeeper-qseecom.c \
      -ldl -o qseecom-gatekeeper-worker
    "$CC" "''${flags[@]}" -Wno-unused-function -pthread -Igoodix \
      gatekeeper/qseecom-secure-storage.c goodix/secure-storage.c \
      -o qseecom-secure-storage
    "$CC" "''${flags[@]}" -Wno-unused-function -pthread -DGOODIX_GFCEP \
      goodix/goodix-service-worker.c goodix/goodix-sz-ops.c goodix/gfcep-qseecom.c \
      -o gfcep-worker
    runHook postBuild
  '';

  doCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  checkPhase = ''
    runHook preCheck
    "$CC" "''${flags[@]}" gatekeeper/test_gatekeeper_qseecom.c -o test-gatekeeper
    ./test-gatekeeper
    "$CC" "''${flags[@]}" -Wno-unused-function goodix/test_secure_storage.c goodix/secure-storage.c -o test-storage
    mkdir storage-fixture
    ./test-storage "$PWD/storage-fixture"
    "$CC" "''${flags[@]}" -DGOODIX_GFCEP goodix/test_gfcep_ops.c goodix/goodix-sz-ops.c -o test-gfcep-ops
    ./test-gfcep-ops
    "$CC" "''${flags[@]}" goodix/test_gfcep_qseecom.c goodix/gfcep-qseecom.c \
      -Wl,--wrap=ioctl -o test-gfcep-qseecom
    ./test-gfcep-qseecom
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 -t "$out/bin" qseecom-gatekeeper-worker qseecom-secure-storage gfcep-worker
    units="$out/lib/systemd/system"
    install -Dm644 -t "$units" gatekeeper/system/qseecom-{gatekeeper.socket,gatekeeper@.service,secure-storage.service}
    substituteInPlace \
      "$units/qseecom-gatekeeper@.service" "$units/qseecom-secure-storage.service" \
      --replace-fail /usr/lib/phonewave-fingerprint/ "$out/bin/"
    substituteInPlace "$units/qseecom-gatekeeper@.service" \
      --replace-fail "ExecStart=$out/bin/qseecom-gatekeeper-worker" \
                     "ExecStart=$out/bin/qseecom-gatekeeper-worker --layout offsets"
    substituteInPlace "$units/qseecom-secure-storage.service" \
      --replace-fail 'ReadWritePaths=-/run/persist/data' ""
    runHook postInstall
  '';

  meta = {
    description = "Phonewave fingerprint, Gatekeeper and protected storage for legacy Qualcomm QSEECOM";
    homepage = "https://github.com/denialwm/phonewave/tree/main/services/fingerprint/gatekeeper";
    license = lib.licenses.lgpl21Plus;
    platforms = [ "aarch64-linux" ];
  };
}
