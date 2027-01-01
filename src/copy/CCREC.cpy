      *> SPDX-License-Identifier: MIT Public trace-receiver record.
       01 CC-REC.
          05 CC-INPUT-LENGTH PIC 9(7).
          05 CC-INPUT        PIC X(1048576).
          05 CC-ALLOW-COUNT  PIC 9(4).
          05 CC-ALLOW        PIC X(136) OCCURS 1024.
          05 CC-DENY-COUNT   PIC 9(4).
          05 CC-DENY         PIC X(136) OCCURS 1024.
          05 CC-STATUS       PIC X(2).
             88 CC-OK        VALUE "00".
             88 CC-SOME      VALUE "01".
             88 CC-BAD       VALUE "40".
             88 CC-LARGE     VALUE "41".
          05 CC-ACCEPTED     PIC 9(3).
          05 CC-REJECTED     PIC 9(3).
          05 CC-REDACTED     PIC 9(3).
          05 CC-OUTPUT-LENGTH PIC 9(7).
          05 CC-OUTPUT       PIC X(1048576).
