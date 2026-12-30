import ctypes
import os
import struct
import sys

ALLOW, REFUSE, KILL = 0x7FFF0000, 0x00050000 | 101, 0x80000000
X86_64, X32, SOCKET, IO_URING_SETUP, AF_UNIX = 0xC000003E, 0x40000000, 41, 425, 1
LOAD, EQUAL, AT_LEAST, RETURN = 0x20, 0x15, 0x35, 0x06
program = [
    (LOAD, 0, 0, 4),
    (EQUAL, 1, 0, X86_64),
    (RETURN, 0, 0, KILL),
    (LOAD, 0, 0, 0),
    (AT_LEAST, 4, 0, X32),
    (EQUAL, 3, 0, IO_URING_SETUP),
    (EQUAL, 0, 3, SOCKET),
    (LOAD, 0, 0, 16),
    (EQUAL, 1, 0, AF_UNIX),
    (RETURN, 0, 0, REFUSE),
    (RETURN, 0, 0, ALLOW),
]
code = ctypes.create_string_buffer(b"".join(struct.pack("HBBI", *step) for step in program))


class Filter(ctypes.Structure):
    _fields_ = [("length", ctypes.c_ushort), ("code", ctypes.c_void_p)]


libc = ctypes.CDLL(None, use_errno=True)
PR_SET_NO_NEW_PRIVS, PR_SET_SECCOMP, FILTER = 38, 22, 2
rules = Filter(len(program), ctypes.addressof(code))
if libc.prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) or libc.prctl(PR_SET_SECCOMP, FILTER, ctypes.byref(rules), 0, 0):
    sys.exit("offline: " + os.strerror(ctypes.get_errno()))
os.closerange(3, 4096)
os.execvp(sys.argv[1], sys.argv[1:])
