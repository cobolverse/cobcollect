      *> SPDX-License-Identifier: MIT
      *> COBCOLLECT. One serialized decoder, independent export.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. COBCOLLECT.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       COPY CCREC.
       01  EVENT-REC.
           05 EVENT-N BINARY-LONG VALUE 0.
           05 HTTP-CODE BINARY-LONG.
           05 ATTEMPTS BINARY-LONG.
           05 BATCH-SIZE BINARY-LONG.
       PROCEDURE DIVISION.
       MAIN-LOGIC.
           ACCEPT EVENT-N FROM ARGUMENT-NUMBER
           IF EVENT-N NOT = 0
               MOVE 2 TO RETURN-CODE
               STOP RUN
           END-IF
           PERFORM FOREVER
               CALL STATIC "CCIO" USING CC-REC EVENT-REC
               EVALUATE EVENT-N
               WHEN 1 PERFORM ADMIT
               WHEN 2 PERFORM EXPORT-RESULT
               WHEN OTHER
                   COMPUTE RETURN-CODE = 0 - EVENT-N
                   EXIT PERFORM
               END-EVALUATE
           END-PERFORM
           STOP RUN.
       ADMIT.
           CALL "CCFILTER" USING CC-REC
           EVALUATE TRUE
           WHEN CC-OK WHEN CC-SOME MOVE 200 TO HTTP-CODE
           WHEN CC-LARGE MOVE 413 TO HTTP-CODE
           WHEN OTHER MOVE 400 TO HTTP-CODE
           END-EVALUATE.
       EXPORT-RESULT.
      *> Event 3 commits, 4 retries, 5 quarantines.
           MOVE 5 TO EVENT-N
           EVALUATE HTTP-CODE
           WHEN 200
               CALL "CCACK" USING CC-REC
               IF CC-OK AND CC-REJECTED <= BATCH-SIZE
                   MOVE 3 TO EVENT-N
               END-IF
           WHEN 0 WHEN 408 WHEN 429 WHEN 502 WHEN 503 WHEN 504
               IF ATTEMPTS < 8 MOVE 4 TO EVENT-N END-IF
           END-EVALUATE.
