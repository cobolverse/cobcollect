      *> SPDX-License-Identifier: MIT
      *> CCFILTER. Bounded JSON cursor, trace-receiver projection.
      *> Compact index entries address the next sibling or tree end.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. CCFILTER.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       COPY CCTIME.
       01 ACK-MODE PIC 9.
       01 WS.
          02 L BINARY-LONG.
          02 P BINARY-LONG.
          02 D BINARY-LONG.
          02 N BINARY-LONG.
          02 K BINARY-LONG.
          02 H BINARY-LONG.
          02 R BINARY-LONG.
          02 S BINARY-LONG.
          02 A BINARY-LONG.
          02 T BINARY-LONG.
          02 I BINARY-LONG.
          02 J BINARY-LONG.
          02 F BINARY-LONG.
          02 E BINARY-LONG.
          02 ITEM-N BINARY-LONG.
          02 Z BINARY-LONG.
          02 V BINARY-LONG.
          02 CUR-CH PIC X.
          02 KEY-START BINARY-LONG.
          02 KEY-SIZE BINARY-LONG.
          02 VALUE-START BINARY-LONG.
          02 U BINARY-LONG.
          02 HIGH-U BINARY-LONG.
          02 B BINARY-LONG.
          02 Q BINARY-LONG.
          02 X BINARY-LONG.
          02 SEEN-N BINARY-LONG.
          02 SELECTOR PIC X(32).
          02 CTX BINARY-LONG.
          02 OUT-P BINARY-LONG.
          02 SPAN-N BINARY-LONG.
          02 VALID-ROW PIC 9.
          02 REDACT-FLAG PIC 9.
          02 GROUP-VALID PIC 9.
          02 GROUP-REDACT PIC 9.
          02 SCOPE-VALID PIC 9.
          02 SCOPE-REDACT PIC 9.
          02 SERVICE-NAME PIC X(128).
          02 SCOPE-NAME PIC X(128).
          02 SCOPE-VERSION PIC X(128).
          02 ATTR-NAME PIC X(128).
          02 TRACE-ID PIC X(32).
          02 SPAN-ID PIC X(16).
          02 PARENT-ID PIC X(16).
          02 ID-SIZE BINARY-LONG.
          02 ID-TEXT PIC X(32).
          02 START-NS PIC X(19).
          02 END-NS PIC X(19).
          02 SPAN-KIND PIC X.
          02 SPAN-STATUS PIC X.
          02 SPAN-FLAGS PIC X(10).
          02 FIELD-NAME PIC X(8).
          02 MATCH-TEXT PIC X(136).
          02 TEXT-VALUE PIC X(128).
          02 MAX-V PIC X(10).
          02 ARRAY-N BINARY-LONG.
          02 SCOPE-N BINARY-LONG.
          02 SERVICE-N BINARY-LONG.
          02 ATTR-GROUP BINARY-LONG.
          02 SPAN-GROUP BINARY-LONG.
          02 EMITTED-R PIC 9.
          02 EMITTED-S PIC 9.
       01 TOKEN-TABLE.
          02 NODE OCCURS 524290.
             03 NT PIC X.
             03 KV BINARY-LONG.
             03 KL BINARY-LONG.
             03 VV BINARY-LONG.
             03 VL BINARY-LONG.
             03 NX BINARY-LONG.
       01 STACK-TABLE.
          02 LEVEL-ROW OCCURS 32.
             03 UP-N BINARY-LONG.
             03 MEMBERS BINARY-LONG.
             03 STATE-N PIC X.
       01 BUF PIC X(1048577).
       01 HEX-DIGITS PIC X(16) VALUE "0123456789abcdef".
       LINKAGE SECTION.
       COPY CCREC.
       PROCEDURE DIVISION USING CC-REC.
       MAIN-LOGIC.
           MOVE 0 TO ACK-MODE
           PERFORM FILTER-INPUT
           GOBACK.
           ENTRY "CCACK" USING CC-REC.
           MOVE 1 TO ACK-MODE
           PERFORM FILTER-INPUT
           GOBACK.
       FILTER-INPUT.
           INITIALIZE WS
           MOVE 0 TO CC-OUTPUT-LENGTH CC-ACCEPTED
               CC-REJECTED CC-REDACTED
           MOVE SPACES TO CC-OUTPUT
           SET CC-BAD TO TRUE
           IF CC-INPUT-LENGTH > 1048576 OR CC-ALLOW-COUNT
               > 1024 OR CC-DENY-COUNT > 1024
               SET CC-LARGE TO TRUE
               GOBACK
           END-IF
           MOVE CC-INPUT-LENGTH TO L
           IF L = 0 GOBACK END-IF
           MOVE CC-INPUT(1:L) TO BUF(1:L)
           MOVE LOW-VALUES TO BUF(L + 1:1)
           SET CC-OK TO TRUE
           MOVE 1 TO P
           PERFORM SKIP-SPACE
           IF BUF(P:1) NOT = "{"
               SET CC-BAD TO TRUE
               GOBACK
           END-IF
           PERFORM PARSE-VALUE
           PERFORM UNTIL D = 0 OR NOT CC-OK
               PERFORM PARSE-CHILD
           END-PERFORM
           IF CC-OK
               PERFORM SKIP-SPACE
               IF P <= L SET CC-BAD TO TRUE END-IF
           END-IF
           IF CC-OK
               IF ACK-MODE = 1
                   PERFORM CHECK-ACK
               ELSE
                   PERFORM PROJECT-DATA
               END-IF
           END-IF
           IF NOT CC-OK AND NOT CC-SOME
               MOVE 0 TO CC-OUTPUT-LENGTH CC-ACCEPTED
                   CC-REDACTED
               MOVE SPACES TO CC-OUTPUT
           END-IF
           GOBACK.
       SKIP-SPACE.
           PERFORM UNTIL P > L
               EVALUATE BUF(P:1)
               WHEN SPACE WHEN X"09" WHEN X"0A" WHEN X"0D"
                   ADD 1 TO P
               WHEN OTHER EXIT PERFORM
               END-EVALUATE
           END-PERFORM.
       PARSE-CHILD.
           PERFORM SKIP-SPACE
           MOVE UP-N(D) TO H
           IF (BUF(P:1) = "}" AND NT(H) = "{") OR
              (BUF(P:1) = "]" AND NT(H) = "[")
               ADD 1 TO P
               COMPUTE NX(H) = N + 1
               SUBTRACT 1 FROM D
               EXIT PARAGRAPH
           END-IF
           IF STATE-N(D) = "C"
               IF BUF(P:1) NOT = ","
                   SET CC-BAD TO TRUE
                   EXIT PARAGRAPH
               END-IF
               ADD 1 TO P
               PERFORM SKIP-SPACE
           END-IF
           MOVE "C" TO STATE-N(D)
           MOVE 0 TO KEY-START KEY-SIZE
           IF NT(H) = "{"
               ADD 1 TO MEMBERS(D)
               IF MEMBERS(D) > 128
                   SET CC-LARGE TO TRUE
                   EXIT PARAGRAPH
               END-IF
               IF BUF(P:1) NOT = '"'
                   SET CC-BAD TO TRUE
                   EXIT PARAGRAPH
               END-IF
               PERFORM PARSE-STRING
               IF NOT CC-OK EXIT PARAGRAPH END-IF
               MOVE VALUE-START TO KEY-START
               COMPUTE KEY-SIZE = Q - VALUE-START
               IF KEY-SIZE > 128
                   SET CC-LARGE TO TRUE
                   EXIT PARAGRAPH
               END-IF
               COMPUTE K = H + 1
               PERFORM UNTIL K > N
                   IF KL(K) = KEY-SIZE AND
                       (KEY-SIZE = 0 OR BUF(KV(K):KEY-SIZE)
                         = BUF(KEY-START:KEY-SIZE))
                       SET CC-BAD TO TRUE
                       EXIT PARAGRAPH
                   END-IF
                   MOVE NX(K) TO K
               END-PERFORM
               PERFORM SKIP-SPACE
               IF BUF(P:1) NOT = ":"
                   SET CC-BAD TO TRUE
                   EXIT PARAGRAPH
               END-IF
               ADD 1 TO P
               PERFORM SKIP-SPACE
           END-IF
           PERFORM PARSE-VALUE.
       PARSE-VALUE.
           ADD 1 TO N
           MOVE KEY-START TO KV(N)
           MOVE KEY-SIZE TO KL(N)
           MOVE P TO VV(N)
           MOVE 0 TO VL(N)
           COMPUTE NX(N) = N + 1
           MOVE BUF(P:1) TO NT(N)
           EVALUATE NT(N)
           WHEN "{" WHEN "["
               IF D >= 32
                   SET CC-LARGE TO TRUE
                   EXIT PARAGRAPH
               END-IF
               ADD 1 TO D P
               MOVE N TO UP-N(D)
               MOVE 0 TO MEMBERS(D)
               MOVE SPACE TO STATE-N(D)
           WHEN '"'
               PERFORM PARSE-STRING
               MOVE VALUE-START TO VV(N)
               COMPUTE VL(N) = Q - VALUE-START
           WHEN "t" WHEN "f" WHEN "n"
               EVALUATE TRUE
               WHEN P + 3 <= L AND BUF(P:4) = "true"
               WHEN P + 3 <= L AND BUF(P:4) = "null"
                   ADD 4 TO P
               WHEN P + 4 <= L AND BUF(P:5) = "false"
                   ADD 5 TO P
               WHEN OTHER SET CC-BAD TO TRUE
               END-EVALUATE
           WHEN "-" WHEN "0" THRU "9"
               MOVE "N" TO NT(N)
               IF BUF(P:1) = "-" ADD 1 TO P END-IF
               IF BUF(P:1) = "0"
                   ADD 1 TO P
               ELSE
                   PERFORM PARSE-DIGITS
               END-IF
               IF BUF(P:1) = "."
                   ADD 1 TO P
                   PERFORM PARSE-DIGITS
               END-IF
               IF BUF(P:1) = "e" OR "E"
                   ADD 1 TO P
                   IF BUF(P:1) = "+" OR "-" ADD 1 TO P END-IF
                   PERFORM PARSE-DIGITS
               END-IF
               COMPUTE VL(N) = P - VV(N)
           WHEN OTHER SET CC-BAD TO TRUE
           END-EVALUATE.
       PARSE-DIGITS.
           MOVE P TO Z
           PERFORM UNTIL BUF(P:1) < "0" OR BUF(P:1) > "9"
               ADD 1 TO P
           END-PERFORM
           IF Z = P SET CC-BAD TO TRUE END-IF.
       PARSE-STRING.
           ADD 1 TO P
           MOVE P TO Q VALUE-START
           PERFORM UNTIL P > L OR NOT CC-OK
               MOVE BUF(P:1) TO CUR-CH
               ADD 1 TO P
               EVALUATE CUR-CH
               WHEN '"' EXIT PARAGRAPH
               WHEN X"00" THRU X"1F" SET CC-BAD TO TRUE
               WHEN X"5C"
                   EVALUATE BUF(P:1)
                   WHEN '"' WHEN "/" WHEN X"5C"
                       MOVE BUF(P:1) TO CUR-CH
                   WHEN "b" MOVE X"08" TO CUR-CH
                   WHEN "f" MOVE X"0C" TO CUR-CH
                   WHEN "n" MOVE X"0A" TO CUR-CH
                   WHEN "r" MOVE X"0D" TO CUR-CH
                   WHEN "t" MOVE X"09" TO CUR-CH
                   WHEN "u"
                       ADD 1 TO P
                       PERFORM UNESCAPE
                       EXIT PERFORM CYCLE
                   WHEN OTHER SET CC-BAD TO TRUE
                   END-EVALUATE
                   ADD 1 TO P
                   MOVE CUR-CH TO BUF(Q:1)
                   ADD 1 TO Q
               WHEN X"80" THRU X"FF"
                   PERFORM UTF-CHAR
               WHEN OTHER
                   MOVE CUR-CH TO BUF(Q:1)
                   ADD 1 TO Q
               END-EVALUATE
           END-PERFORM
           SET CC-BAD TO TRUE.
       UTF-CHAR.
           EVALUATE CUR-CH
           WHEN X"C2" THRU X"DF" MOVE 1 TO B
           WHEN X"E0" THRU X"EF" MOVE 2 TO B
           WHEN X"F0" THRU X"F4" MOVE 3 TO B
           WHEN OTHER SET CC-BAD TO TRUE EXIT PARAGRAPH
           END-EVALUATE
           IF (CUR-CH = X"E0" AND BUF(P:1) < X"A0") OR
              (CUR-CH = X"ED" AND BUF(P:1) >= X"A0") OR
              (CUR-CH = X"F0" AND BUF(P:1) < X"90") OR
              (CUR-CH = X"F4" AND BUF(P:1) >= X"90")
               SET CC-BAD TO TRUE EXIT PARAGRAPH
           END-IF
           MOVE CUR-CH TO BUF(Q:1)
           ADD 1 TO Q
           PERFORM B TIMES
               IF BUF(P:1) < X"80" OR BUF(P:1) > X"BF"
                   SET CC-BAD TO TRUE EXIT PARAGRAPH
               END-IF
               MOVE BUF(P:1) TO BUF(Q:1)
               ADD 1 TO Q P
           END-PERFORM.
       HEX-UNIT.
           MOVE 0 TO U
           PERFORM 4 TIMES
               MOVE FUNCTION LOWER-CASE(BUF(P:1)) TO CUR-CH
               PERFORM VARYING X FROM 1 BY 1 UNTIL X > 16
                   IF CUR-CH = HEX-DIGITS(X:1) EXIT PERFORM END-IF
               END-PERFORM
               IF X > 16 SET CC-BAD TO TRUE EXIT PARAGRAPH
               END-IF
               COMPUTE U = 16 * U + X - 1
               ADD 1 TO P
           END-PERFORM.
       UNESCAPE.
           PERFORM HEX-UNIT
           IF NOT CC-OK EXIT PARAGRAPH END-IF
           IF U >= 55296 AND U <= 57343
               IF U >= 56320 OR P + 1 > L OR
                   BUF(P:2) NOT = X"5C75"
                   SET CC-BAD TO TRUE EXIT PARAGRAPH
               END-IF
               MOVE U TO HIGH-U
               ADD 2 TO P
               PERFORM HEX-UNIT
               IF U < 56320 OR U > 57343 OR NOT CC-OK
                   SET CC-BAD TO TRUE EXIT PARAGRAPH
               END-IF
               COMPUTE U = 65536 + (HIGH-U - 55296)
                   * 1024 + U - 56320
           END-IF
           EVALUATE TRUE
           WHEN U < 128 MOVE 0 TO B V
           WHEN U < 2048 MOVE 1 TO B MOVE 192 TO V
           WHEN U < 65536 MOVE 2 TO B MOVE 224 TO V
           WHEN OTHER MOVE 3 TO B MOVE 240 TO V
           END-EVALUATE
           COMPUTE X = Q + B
           PERFORM B TIMES
               MOVE FUNCTION CHAR(129 + FUNCTION MOD(U, 64))
                   TO BUF(X:1)
               DIVIDE 64 INTO U
               SUBTRACT 1 FROM X
           END-PERFORM
           MOVE FUNCTION CHAR(V + U + 1) TO BUF(Q:1)
           COMPUTE Q = Q + B + 1.
       FIND-FIELD.
           COMPUTE F = CTX + 1
           PERFORM UNTIL F >= NX(CTX)
               IF KL(F) = FUNCTION LENGTH(
                   FUNCTION TRIM(SELECTOR))
                   AND BUF(KV(F):KL(F)) = SELECTOR
                   EXIT PARAGRAPH
               END-IF
               MOVE NX(F) TO F
           END-PERFORM
           MOVE 0 TO F.
       PROJECT-DATA.
           MOVE 1 TO CTX OUT-P
           MOVE "resourceSpans" TO SELECTOR
           PERFORM FIND-FIELD
           IF F = 0 EXIT PARAGRAPH END-IF
           IF NT(F) NOT = "[" SET CC-BAD TO TRUE
               EXIT PARAGRAPH END-IF
           MOVE F TO ARRAY-N
           STRING '{"resourceSpans":[' INTO CC-OUTPUT
               POINTER OUT-P
           COMPUTE R = ARRAY-N + 1
           PERFORM UNTIL R >= NX(ARRAY-N) OR NOT CC-OK
               PERFORM PROJECT-RESOURCE
               MOVE NX(R) TO R
           END-PERFORM
           IF NOT CC-OK EXIT PARAGRAPH END-IF
           IF CC-ACCEPTED = 0
               IF CC-REJECTED > 0 SET CC-BAD TO TRUE END-IF
               MOVE SPACES TO CC-OUTPUT
           ELSE
               STRING "]}" INTO CC-OUTPUT POINTER OUT-P
               COMPUTE CC-OUTPUT-LENGTH = OUT-P - 1
               IF CC-REJECTED > 0 SET CC-SOME TO TRUE END-IF
           END-IF.
       PROJECT-RESOURCE.
           IF NT(R) NOT = "{" SET CC-BAD TO TRUE
               EXIT PARAGRAPH END-IF
           MOVE 0 TO SEEN-N REDACT-FLAG EMITTED-R
           MOVE 1 TO VALID-ROW
           MOVE R TO CTX
           MOVE "resource" TO SELECTOR
           PERFORM FIND-FIELD
           IF F > 0
               IF NT(F) NOT = "{" SET CC-BAD TO TRUE
                   EXIT PARAGRAPH END-IF
               MOVE F TO CTX
               MOVE "attributes" TO SELECTOR
               PERFORM FIND-FIELD
               IF F > 0 PERFORM FIND-SERVICE END-IF
           END-IF
           IF SEEN-N NOT = 1 MOVE 0 TO VALID-ROW END-IF
           MOVE VALID-ROW TO GROUP-VALID
           MOVE REDACT-FLAG TO GROUP-REDACT
           MOVE R TO CTX
           MOVE "scopeSpans" TO SELECTOR
           PERFORM FIND-FIELD
           IF F = 0 EXIT PARAGRAPH END-IF
           IF NT(F) NOT = "[" SET CC-BAD TO TRUE
               EXIT PARAGRAPH END-IF
           MOVE F TO SCOPE-N
           COMPUTE S = SCOPE-N + 1
           PERFORM UNTIL S >= NX(SCOPE-N) OR NOT CC-OK
               PERFORM PROJECT-SCOPE
               MOVE NX(S) TO S
           END-PERFORM
           IF EMITTED-R = 1
               STRING "]}" INTO CC-OUTPUT POINTER OUT-P
           END-IF.
       FIND-SERVICE.
           IF NT(F) NOT = "[" SET CC-BAD TO TRUE
               EXIT PARAGRAPH END-IF
           MOVE F TO ATTR-GROUP
           COMPUTE A = ATTR-GROUP + 1
           PERFORM UNTIL A >= NX(ATTR-GROUP)
               IF NT(A) NOT = "{" SET CC-BAD TO TRUE
                   EXIT PARAGRAPH END-IF
               MOVE A TO CTX
               MOVE "key" TO SELECTOR PERFORM FIND-FIELD
               IF F > 0 AND NT(F) = '"' AND VL(F) = 12
                   AND BUF(VV(F):12) = "service.name"
                   ADD 1 TO SEEN-N
                   MOVE "value" TO SELECTOR PERFORM FIND-FIELD
                   IF F = 0 OR NT(F) NOT = "{"
                       MOVE 0 TO VALID-ROW
                   ELSE
                       MOVE F TO CTX
                       MOVE "stringValue" TO SELECTOR
                       MOVE "service" TO FIELD-NAME
                       PERFORM CHECK-LABEL
                       MOVE TEXT-VALUE TO SERVICE-NAME
                   END-IF
               END-IF
               MOVE NX(A) TO A
           END-PERFORM.
       CHECK-LABEL.
           PERFORM FIND-FIELD
           MOVE SPACES TO TEXT-VALUE
           IF F = 0 OR (NT(F) = '"' AND VL(F) = 0)
               IF FIELD-NAME = "service" OR "span"
                   MOVE 0 TO VALID-ROW
               END-IF
               EXIT PARAGRAPH
           END-IF
           IF NT(F) NOT = '"' OR VL(F) > 128
               MOVE 0 TO VALID-ROW EXIT PARAGRAPH
           END-IF
           MOVE SPACES TO MATCH-TEXT
           STRING FUNCTION TRIM(FIELD-NAME) "="
               BUF(VV(F):VL(F)) INTO MATCH-TEXT
           IF BUF(VV(F) + VL(F) - 1:1) NOT = SPACE
               PERFORM VARYING I FROM 1 BY 1
                   UNTIL I > CC-ALLOW-COUNT
                   IF CC-ALLOW(I) = MATCH-TEXT
                       PERFORM VARYING J FROM 1 BY 1
                           UNTIL J > CC-DENY-COUNT
                           IF CC-DENY(J) = MATCH-TEXT
                               EXIT PERFORM
                           END-IF
                       END-PERFORM
                       IF J > CC-DENY-COUNT
                           MOVE BUF(VV(F):VL(F)) TO TEXT-VALUE
                           EXIT PARAGRAPH
                       END-IF
                       EXIT PERFORM
                   END-IF
               END-PERFORM
           END-IF
           MOVE "redacted" TO TEXT-VALUE
           MOVE 1 TO REDACT-FLAG.
       PROJECT-SCOPE.
           IF NT(S) NOT = "{" SET CC-BAD TO TRUE
               EXIT PARAGRAPH END-IF
           MOVE GROUP-VALID TO VALID-ROW
           MOVE GROUP-REDACT TO REDACT-FLAG
           MOVE 0 TO EMITTED-S
           MOVE SPACES TO SCOPE-NAME SCOPE-VERSION
           MOVE S TO CTX
           MOVE "scope" TO SELECTOR PERFORM FIND-FIELD
           IF F > 0
               IF NT(F) NOT = "{" SET CC-BAD TO TRUE
                   EXIT PARAGRAPH END-IF
               MOVE F TO CTX
               MOVE "scope" TO FIELD-NAME
               MOVE "name" TO SELECTOR PERFORM CHECK-LABEL
               MOVE TEXT-VALUE TO SCOPE-NAME
               MOVE "version" TO FIELD-NAME
               MOVE "version" TO SELECTOR PERFORM CHECK-LABEL
               MOVE TEXT-VALUE TO SCOPE-VERSION
           END-IF
           MOVE VALID-ROW TO SCOPE-VALID
           MOVE REDACT-FLAG TO SCOPE-REDACT
           MOVE S TO CTX
           MOVE "spans" TO SELECTOR PERFORM FIND-FIELD
           IF F = 0 EXIT PARAGRAPH END-IF
           IF NT(F) NOT = "[" SET CC-BAD TO TRUE
               EXIT PARAGRAPH END-IF
           MOVE F TO SPAN-GROUP
           COMPUTE T = SPAN-GROUP + 1
           PERFORM UNTIL T >= NX(SPAN-GROUP) OR NOT CC-OK
               ADD 1 TO SPAN-N
               IF SPAN-N > 128 SET CC-LARGE TO TRUE
                   EXIT PARAGRAPH END-IF
               IF NT(T) NOT = "{" SET CC-BAD TO TRUE
                   EXIT PARAGRAPH END-IF
               PERFORM PROJECT-SPAN
               MOVE NX(T) TO T
           END-PERFORM
           IF EMITTED-S = 1
               STRING "]}" INTO CC-OUTPUT POINTER OUT-P
           END-IF.
       PROJECT-SPAN.
           MOVE SCOPE-VALID TO VALID-ROW
           MOVE SCOPE-REDACT TO REDACT-FLAG
           MOVE T TO CTX
           MOVE "span" TO FIELD-NAME
           MOVE "name" TO SELECTOR PERFORM CHECK-LABEL
           MOVE TEXT-VALUE TO ATTR-NAME
           MOVE 32 TO ID-SIZE
           MOVE "traceId" TO SELECTOR PERFORM EXTRACT-ID
           MOVE ID-TEXT TO TRACE-ID
           MOVE 16 TO ID-SIZE
           MOVE "spanId" TO SELECTOR PERFORM EXTRACT-ID
           MOVE ID-TEXT(1:16) TO SPAN-ID
           MOVE "parentSpanId" TO SELECTOR PERFORM EXTRACT-ID
           MOVE ID-TEXT(1:16) TO PARENT-ID
           IF PARENT-ID = SPAN-ID MOVE 0 TO VALID-ROW END-IF
           MOVE "startTimeUnixNano" TO SELECTOR
           PERFORM EXTRACT-NS
           MOVE TS-RESULT TO START-NS
           MOVE "endTimeUnixNano" TO SELECTOR
           PERFORM EXTRACT-NS
           MOVE TS-RESULT TO END-NS
           IF END-NS < START-NS MOVE 0 TO VALID-ROW END-IF
           MOVE "kind" TO SELECTOR MOVE "5" TO MAX-V
           PERFORM EXTRACT-UINT MOVE TEXT-VALUE(1:1) TO SPAN-KIND
           MOVE "flags" TO SELECTOR MOVE "4294967295" TO MAX-V
           PERFORM EXTRACT-UINT MOVE TEXT-VALUE(1:10) TO SPAN-FLAGS
           MOVE "status" TO SELECTOR PERFORM FIND-FIELD
           MOVE "0" TO SPAN-STATUS
           IF F > 0
               IF NT(F) = "{"
                   MOVE F TO CTX
                   MOVE "code" TO SELECTOR MOVE "2" TO MAX-V
                   PERFORM EXTRACT-UINT
                   MOVE TEXT-VALUE(1:1) TO SPAN-STATUS
               ELSE
                   MOVE 0 TO VALID-ROW
               END-IF
           END-IF
           IF VALID-ROW = 0
               ADD 1 TO CC-REJECTED
           ELSE
               PERFORM EMIT-SPAN
               ADD 1 TO CC-ACCEPTED
               ADD REDACT-FLAG TO CC-REDACTED
           END-IF.
       EXTRACT-ID.
           MOVE SPACES TO ID-TEXT
           PERFORM FIND-FIELD
           IF SELECTOR = "parentSpanId" AND
               (F = 0 OR (NT(F) = '"' AND VL(F) = 0))
               EXIT PARAGRAPH
           END-IF
           IF F = 0 OR NT(F) NOT = '"' OR VL(F) NOT = ID-SIZE
               MOVE 0 TO VALID-ROW EXIT PARAGRAPH
           END-IF
           MOVE FUNCTION LOWER-CASE(BUF(VV(F):VL(F))) TO ID-TEXT
           IF ID-TEXT(1:ID-SIZE) = ALL "0"
               MOVE 0 TO VALID-ROW
           END-IF
           PERFORM VARYING I FROM 1 BY 1 UNTIL I > ID-SIZE
               EVALUATE ID-TEXT(I:1)
               WHEN "0" THRU "9" WHEN "a" THRU "f" CONTINUE
               WHEN OTHER MOVE 0 TO VALID-ROW
               END-EVALUATE
           END-PERFORM.
       EXTRACT-NS.
           PERFORM FIND-FIELD
           MOVE SPACES TO TS-RESULT
           IF F = 0 OR (NT(F) NOT = '"' AND NOT = "N")
              OR VL(F) = 0
               MOVE 0 TO VALID-ROW EXIT PARAGRAPH
           END-IF
           MOVE VV(F) TO I
           MOVE VL(F) TO J
           PERFORM UNTIL J < 20 OR BUF(I:1) NOT = "0"
               ADD 1 TO I SUBTRACT 1 FROM J
           END-PERFORM
           IF J > 19 OR BUF(I + J - 1:1) = SPACE
               MOVE 0 TO VALID-ROW EXIT PARAGRAPH
           END-IF
           MOVE BUF(I:J) TO TS-TEXT
           CALL "CCTS" USING CC-TIME
           IF NOT TS-OK MOVE 0 TO VALID-ROW END-IF.
       EXTRACT-UINT.
           MOVE "0" TO TEXT-VALUE
           PERFORM FIND-FIELD
           IF F = 0 EXIT PARAGRAPH END-IF
           IF NT(F) NOT = "N" OR VL(F) > 10
              OR BUF(VV(F):VL(F)) IS NOT NUMERIC
              OR FUNCTION NUMVAL(BUF(VV(F):VL(F))) >
                 FUNCTION NUMVAL(MAX-V)
               MOVE 0 TO VALID-ROW EXIT PARAGRAPH
           END-IF
           MOVE BUF(VV(F):VL(F)) TO TEXT-VALUE.
       EMIT-SPAN.
           IF EMITTED-R = 0
               IF CC-ACCEPTED > 0 PERFORM COMMA-SEP END-IF
               STRING '{"resource":{"attributes":[{"key":'
                   '"service.name","value":{"stringValue":"'
                   FUNCTION TRIM(SERVICE-NAME)
                   '"}}]},"scopeSpans":['
                   INTO CC-OUTPUT POINTER OUT-P
               MOVE 1 TO EMITTED-R
           ELSE
               PERFORM COMMA-SEP
           END-IF
           IF EMITTED-S = 0
               STRING '{"scope":{' INTO CC-OUTPUT POINTER OUT-P
               IF SCOPE-NAME NOT = SPACES
                   STRING '"name":"' FUNCTION TRIM(SCOPE-NAME)
                       '"' INTO CC-OUTPUT POINTER OUT-P
               END-IF
               IF SCOPE-VERSION NOT = SPACES
                   IF SCOPE-NAME NOT = SPACES
                       PERFORM COMMA-SEP
                   END-IF
                   STRING '"version":"'
                       FUNCTION TRIM(SCOPE-VERSION) '"'
                       INTO CC-OUTPUT POINTER OUT-P
               END-IF
               STRING '},"spans":[' INTO CC-OUTPUT POINTER OUT-P
               MOVE 1 TO EMITTED-S
           END-IF
           STRING '{"name":"' FUNCTION TRIM(ATTR-NAME)
               '","traceId":"' TRACE-ID '","spanId":"' SPAN-ID
               '"' INTO CC-OUTPUT POINTER OUT-P
           IF PARENT-ID NOT = SPACES
               STRING ',"parentSpanId":"' PARENT-ID '"'
                   INTO CC-OUTPUT POINTER OUT-P
           END-IF
           MOVE 1 TO I J
           PERFORM UNTIL START-NS(I:1) NOT = "0"
               ADD 1 TO I END-PERFORM
           PERFORM UNTIL END-NS(J:1) NOT = "0"
               ADD 1 TO J END-PERFORM
           STRING ',"startTimeUnixNano":"' START-NS(I:)
               '","endTimeUnixNano":"' END-NS(J:)
               '","flags":' FUNCTION TRIM(SPAN-FLAGS)
               ',"kind":' SPAN-KIND ',"status":{"code":'
               SPAN-STATUS '}}' INTO CC-OUTPUT POINTER OUT-P.
       COMMA-SEP.
           STRING "," INTO CC-OUTPUT POINTER OUT-P.
       CHECK-ACK.
           MOVE 1 TO CTX
           MOVE "partialSuccess" TO SELECTOR PERFORM FIND-FIELD
           IF F = 0 EXIT PARAGRAPH END-IF
           IF NT(F) NOT = "{" SET CC-BAD TO TRUE
               EXIT PARAGRAPH END-IF
           MOVE F TO CTX
           MOVE "errorMessage" TO SELECTOR PERFORM FIND-FIELD
           IF F > 0 AND NT(F) NOT = '"'
               SET CC-BAD TO TRUE EXIT PARAGRAPH
           END-IF
           MOVE "rejectedSpans" TO SELECTOR PERFORM FIND-FIELD
           IF F = 0 EXIT PARAGRAPH END-IF
           IF (NT(F) NOT = '"' AND NOT = "N") OR VL(F) = 0
              OR VL(F) > 3 OR BUF(VV(F):VL(F)) NOT NUMERIC
               SET CC-BAD TO TRUE
           ELSE
               COMPUTE CC-REJECTED =
                   FUNCTION NUMVAL(BUF(VV(F):VL(F)))
           END-IF.
