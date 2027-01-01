      *> SPDX-License-Identifier: MIT
      *> FACTORY. One deterministic tenth-second observation.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. FACTORY.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01 I PIC S9(9) COMP-5.
       01 J PIC S9(9) COMP-5.
       01 CANDIDATE PIC S9(9) COMP-5.
       01 EARLIEST PIC S9(9) COMP-5.
       01 WAIT-N PIC S9(9) COMP-5.
       LINKAGE SECTION.
       01 DATA-REC.
          05 RATE-N PIC S9(9) COMP-5.
          05 BATCH-N PIC S9(9) COMP-5.
          05 CAP-N PIC S9(9) COMP-5.
          05 SAMPLE-N PIC S9(9) COMP-5.
          05 DELAY-N PIC S9(9) COMP-5.
          05 DOWN-N PIC S9(9) COMP-5.
          05 TICK-N PIC S9(9) COMP-5.
          05 FRACTION-N PIC S9(9) COMP-5.
          05 CREDIT-N PIC S9(9) COMP-5.
          05 LOADING-N PIC S9(9) COMP-5.
          05 ACTIVE-N PIC S9(9) COMP-5.
          05 SERIAL-N PIC S9(9) COMP-5.
          05 OFFERED-N PIC S9(9) COMP-5.
          05 REFUSED-N PIC S9(9) COMP-5.
          05 SHIPPED-N PIC S9(9) COMP-5.
          05 OCCUPIED-N PIC S9(9) COMP-5.
          05 RETRIES-N PIC S9(9) COMP-5.
          05 HELD-N PIC S9(9) COMP-5.
          05 PALLET-ROW OCCURS 64 TIMES.
             10 ID-N PIC S9(9) COMP-5.
             10 ARRIVED-N PIC S9(9) COMP-5.
             10 DUE-N PIC S9(9) COMP-5.
             10 TRIES-N PIC S9(9) COMP-5.
       PROCEDURE DIVISION USING DATA-REC.
       MAIN-LOGIC.
           IF TICK-N < 36000
               COMPUTE TICK-N = TICK-N + 1
               IF ACTIVE-N > 0
                   IF DUE-N(ACTIVE-N) <= TICK-N
                       PERFORM FINISH-BATCH
                   END-IF
               END-IF
               COMPUTE FRACTION-N = FRACTION-N + RATE-N
               PERFORM OFFER-ONE VARYING J FROM 1 BY 1
                   UNTIL J > 100
               IF ACTIVE-N = 0
                   COMPUTE EARLIEST = SERIAL-N + 1
                   PERFORM FIND-OLDEST VARYING I FROM 1 BY 1
                       UNTIL I > CAP-N
                   IF ACTIVE-N > 0
                       COMPUTE DUE-N(ACTIVE-N) = TICK-N + DELAY-N
                       COMPUTE TRIES-N(ACTIVE-N) =
                           TRIES-N(ACTIVE-N) + 1
                   END-IF
               END-IF
           END-IF
           GOBACK.
       FINISH-BATCH.
           IF DOWN-N = 0
               COMPUTE SHIPPED-N = SHIPPED-N + BATCH-N
               COMPUTE OCCUPIED-N = OCCUPIED-N - 1
               MOVE 0 TO ID-N(ACTIVE-N)
           ELSE
               IF TRIES-N(ACTIVE-N) >= 8
                   COMPUTE HELD-N = HELD-N + 1
                   MOVE 99999 TO DUE-N(ACTIVE-N)
               ELSE
                   COMPUTE RETRIES-N = RETRIES-N + 1
                   MOVE 10 TO WAIT-N
                   PERFORM DOUBLE-WAIT VARYING I FROM 2 BY 1
                       UNTIL I > TRIES-N(ACTIVE-N)
                   IF WAIT-N > 600
                       MOVE 600 TO WAIT-N
                   END-IF
                   COMPUTE DUE-N(ACTIVE-N) = TICK-N + WAIT-N
               END-IF
           END-IF
           MOVE 0 TO ACTIVE-N.
       DOUBLE-WAIT.
           COMPUTE WAIT-N = WAIT-N * 2.
       OFFER-ONE.
           IF FRACTION-N >= 10
               COMPUTE FRACTION-N = FRACTION-N - 10
               COMPUTE OFFERED-N = OFFERED-N + 1
               COMPUTE CREDIT-N = CREDIT-N + SAMPLE-N
               IF CREDIT-N >= 100
                   COMPUTE CREDIT-N = CREDIT-N - 100
                   COMPUTE LOADING-N = LOADING-N + 1
                   IF LOADING-N >= BATCH-N
                       PERFORM ADMIT-BATCH
                   END-IF
               END-IF
           END-IF.
       ADMIT-BATCH.
           MOVE 0 TO LOADING-N
           IF OCCUPIED-N >= CAP-N
               COMPUTE REFUSED-N = REFUSED-N + BATCH-N
           ELSE
               MOVE 0 TO CANDIDATE
               PERFORM FREE-SLOT VARYING I FROM 1 BY 1
                   UNTIL I > CAP-N
               COMPUTE OCCUPIED-N = OCCUPIED-N + 1
               COMPUTE SERIAL-N = SERIAL-N + 1
               MOVE SERIAL-N TO ID-N(CANDIDATE)
               MOVE TICK-N TO ARRIVED-N(CANDIDATE)
               MOVE TICK-N TO DUE-N(CANDIDATE)
               MOVE 0 TO TRIES-N(CANDIDATE)
           END-IF.
       FREE-SLOT.
           IF ID-N(I) = 0 AND CANDIDATE = 0
               MOVE I TO CANDIDATE
           END-IF.
       FIND-OLDEST.
           IF ID-N(I) > 0 AND ID-N(I) < EARLIEST
               AND DUE-N(I) <= TICK-N
               MOVE I TO ACTIVE-N
               MOVE ID-N(I) TO EARLIEST
           END-IF.
