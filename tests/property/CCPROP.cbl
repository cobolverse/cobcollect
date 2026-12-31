      *> SPDX-License-Identifier: MIT
      *> Interactive driver for compact synthetic test messages.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. CCPROP.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       COPY CCREC.
       01 LINE-TEXT PIC X(4096).
       PROCEDURE DIVISION.
       MAIN-LOGIC.
           MOVE 2 TO CC-ALLOW-COUNT
           MOVE "service=bench" TO CC-ALLOW(1)
           MOVE "span=ARITH" TO CC-ALLOW(2)
           MOVE 0 TO CC-DENY-COUNT
           PERFORM FOREVER
               MOVE SPACES TO LINE-TEXT
               ACCEPT LINE-TEXT
               IF LINE-TEXT = SPACE EXIT PERFORM END-IF
               COMPUTE CC-INPUT-LENGTH =
                   FUNCTION LENGTH(FUNCTION TRIM(LINE-TEXT))
               MOVE LINE-TEXT TO CC-INPUT(1:4096)
               IF LINE-TEXT = "OVERSIZE"
                   MOVE 1048577 TO CC-INPUT-LENGTH
               END-IF
               IF LINE-TEXT = "ROWS"
                   MOVE 1025 TO CC-ALLOW-COUNT
               END-IF
               CALL "CCFILTER" USING CC-REC
               DISPLAY CC-STATUS ":" CC-ACCEPTED ":"
                   CC-REJECTED ":" CC-REDACTED ":"
                   FUNCTION TRIM(CC-OUTPUT)
               MOVE 2 TO CC-ALLOW-COUNT
           END-PERFORM
           STOP RUN.
