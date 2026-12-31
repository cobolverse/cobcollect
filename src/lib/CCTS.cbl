      *> SPDX-License-Identifier: MIT
      *> CCTS. Portable timestamp validator for trace-receiver.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. CCTS.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01  POS-N PIC 99.
       01  WIDTH-N PIC 99.
       01  SHIFTED-N PIC X(18).
       LINKAGE SECTION.
       COPY CCTIME.
       PROCEDURE DIVISION USING CC-TIME.
       MAIN-LOGIC.
           PERFORM CHECK-TIME
           GOBACK.
       CHECK-TIME.
           SET TS-OK TO TRUE
           MOVE ALL "0" TO TS-RESULT
           MOVE 0 TO WIDTH-N
           MOVE 1 TO POS-N
           PERFORM UNTIL POS-N > 19
               IF TS-TEXT(POS-N:1) NOT = SPACE
                   IF TS-TEXT(POS-N:1) < "0" OR TS-TEXT(POS-N:1) > "9"
                       SET TS-BAD TO TRUE
                   END-IF
                   ADD 1 TO WIDTH-N
                   IF WIDTH-N NOT = POS-N
                       SET TS-BAD TO TRUE
                   END-IF
                   MOVE TS-RESULT(2:18) TO SHIFTED-N
                   MOVE SHIFTED-N TO TS-RESULT(1:18)
                   MOVE TS-TEXT(POS-N:1) TO TS-RESULT(19:1)
               END-IF
               ADD 1 TO POS-N
           END-PERFORM
           IF TS-RESULT > "9223372036854775807"
               OR TS-RESULT = "0000000000000000000"
               SET TS-BAD TO TRUE
           END-IF
           IF TS-BAD
               MOVE SPACES TO TS-RESULT
           END-IF.
