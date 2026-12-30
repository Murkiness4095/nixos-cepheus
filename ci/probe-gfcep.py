#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
import ctypes
import errno
import fcntl
import struct
import time


APP_NAME = b"gfcep"
APP_START = 0xC0489706
APP_STOP = 0x40089707
SEND_MODIFIED = 0xC0389709
POWER_ON = 0x6707


def require_transport(transport):
    try:
        fcntl.ioctl(transport, SEND_MODIFIED, bytes(56))
    except OSError as error:
        if error.errno == errno.EINVAL:
            return
        if error.errno == errno.ENOTTY:
            raise SystemExit("Kernel does not support the protected-CDSP QSEECOM transport") from None
        raise
    raise RuntimeError("QSEECOM accepted an invalid request")


def exchange(transport, app_id, ordinal, command, size):
    packet = ctypes.create_string_buffer(size)
    struct.pack_into("<III", packet, 0, 0, 1002, command)
    request = ctypes.create_string_buffer(64)
    response = ctypes.create_string_buffer(64)
    seconds, nanoseconds = divmod(time.time_ns(), 1_000_000_000)
    local = time.localtime(seconds)
    msec = (local.tm_hour * 3600 + local.tm_min * 60 + local.tm_sec) * 1000
    msec += nanoseconds // 1_000_000
    struct.pack_into("<II4xQ", request, 4, size, ordinal, msec)
    args = struct.pack("<IIIIQQQIIII", app_id, 64, 64, 0,
                       ctypes.addressof(request), ctypes.addressof(response),
                       ctypes.addressof(packet), size, 0, 32, 36)
    fcntl.ioctl(transport, SEND_MODIFIED, args)
    ta_status, = struct.unpack_from("<I", response, 28)
    packet_status, = struct.unpack_from("<I", packet, 12)
    if ta_status or packet_status:
        raise RuntimeError(f"gfcep 1002/{command}: transport={ta_status}, command={packet_status}")
    return packet.raw[28:]


def main():
    with open("/dev/qseecom_app", "r+b", buffering=0) as transport:
        require_transport(transport)
        with open("/dev/tee_fp", "r+b", buffering=0) as sensor:
            fcntl.ioctl(sensor, POWER_ON)
            app = bytearray(struct.pack("<64sII", APP_NAME, 0, 0))
            fcntl.ioctl(transport, APP_START, app)
            app_id, = struct.unpack_from("<I", app, 64)
            ordinal = 1
            try:
                exchange(transport, app_id, ordinal, 9, 28)
                try:
                    ordinal += 1
                    exchange(transport, app_id, ordinal, 0, 28)
                    ordinal += 1
                    fields = struct.unpack("<4I", exchange(transport, app_id, ordinal, 1, 44))
                    if not any(fields):
                        raise RuntimeError("gfcep returned an empty sensor identifier")
                    print("gfcep sensor fields:", *(f"{value:08x}" for value in fields))
                finally:
                    exchange(transport, app_id, ordinal + 1, 8, 28)
            finally:
                fcntl.ioctl(transport, APP_STOP, struct.pack("<II", app_id, 0))


if __name__ == "__main__":
    main()
