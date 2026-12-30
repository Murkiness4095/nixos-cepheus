{
  fetchFromGitHub,
  lib,
  phonewave,
  stdenv,
}:
let
  minkipc = fetchFromGitHub {
  quic-teec = fetchFromGitHub {
    owner = "qualcomm";
    repo = "quic-teec";
    rev = "736419e25a2033aac3292a10a93e394a90750ca3";
    hash = "sha256-TyUSlpPoShpEdyfoWZbQKN6o26Yoj9Ca0ESGhSSzsDA=";
  };
  qcbor = fetchFromGitHub {
    owner = "laurencelundblade";
    repo = "QCBOR";
    rev = "a3fce5f34d7b30f12d7b9161185171c6fe137737";
    hash = "sha256-TyUSlpPoShpEdyfoWZbQKN6o26Yoj3Pygu4=";
  };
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
  goodix = phonewave + "/services/fingerprint/goodix";

  env.NIX_CFLAGS_COMPILE = toString [
    "-I${minkipc}/listeners/libfsservice/fs"
    "-I${minkipc}/listeners/libfsservice/gpfs"
    "-I${minkipc}/listeners/libfsservice/cmn"
  ];

  buildPhase = ''
    runHook preBuild
    flags=(-std=gnu11 -O2 -Wall -Wextra -Werror -Iuff/include -I''${goodix} -I''${quic-teec}/libqcomtee/include -I''${quic-teec}/libqcomtee/src -I''${qcbor}/inc -I''${minkipc}/listeners/libfsservice/fs -I''${minkipc}/listeners/libfsservice/gpfs -I''${minkipc}/listeners/libfsservice/cmn)
    "$CC" "''${flags[@]}" -pthread -DGATEKEEPER_STATE_DIRECTORY="/var/lib/qseecom-gatekeeper" \
      "$goodix/goodix-service-worker.c" "$goodix/goodix-worker-ops.c" "$goodix/goodix-sz-ops.c" \
      "$goodix/keymaster-shared-secret.c" "$goodix/keymaster-wrapped-key.c" "$goodix/keymaster-qti.c" \
      "$quic-teec/libqcomtee/src/qcomtee_object.c" "$quic-teec/libqcomtee/src/objects/credentials_obj.c" "$quic-teec/libqcomtee/src/objects/mem_obj.c" \
      "$qcbor/src/UsefulBuf.c" "$qcbor/src/ieee754.c" "$qcbor/src/qcbor_encode.c" "$qcbor/src/qcbor_decode.c" "$qcbor/src/qcbor_err_to_str.c" \
      -o qseecom-goodix-worker
    "$CC" "''${flags[@]}" \
      '-DGATEKEEPER_STATE_DIRECTORY="/var/lib/qseecom-gatekeeper"' \
      gatekeeper/gatekeeper-worker.c gatekeeper/gatekeeper-qseecom.c \
      -ldl -o qseecom-gatekeeper-worker
    "$CC" "''${flags[@]}" -Wno-unused-function -pthread -Igoodix \
      gatekeeper/qseecom-secure-storage.c goodix/secure-storage.c \
      -o qseecom-secure-storage
    runHook postBuild
  '';

  doCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  checkPhase = ''
    runHook preCheck
    "$CC" "''${flags[@]}" gatekeeper/test_gatekeeper_qseecom.c -o test-gatekeeper
    ./test-gatekeeper
    "$CC" "''${flags[@]}" goodix/test_secure_storage.c goodix/secure-storage.c -o test-storage
    mkdir storage-fixture
    ./test-storage "$PWD/storage-fixture"
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 -t "$out/bin" qseecom-gatekeeper-worker qseecom-secure-storage qseecom-goodix-worker
    units="$out/lib/systemd/system"
    install -Dm644 -t "$units" gatekeeper/system/qseecom-{gatekeeper.socket,gatekeeper@.service,secure-storage.service}
    substituteInPlace \
      "$units/qseecom-gatekeeper@.service" "$units/qseecom-secure-storage.service" \
      --replace-fail /usr/lib/phonewave-fingerprint/ "$out/bin/"
    runHook postInstall
  '';

  meta = {
    description = "Phonewave Gatekeeper and protected storage for legacy Qualcomm QSEECOM";
    homepage = "https://github.com/denialwm/phonewave/tree/main/services/fingerprint/gatekeeper";
    license = lib.licenses.lgpl21Plus;
    platforms = [ "aarch64-linux" ];
  };
}
