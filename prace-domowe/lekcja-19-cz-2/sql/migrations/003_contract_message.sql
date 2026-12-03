BEGIN;

ALTER TABLE test_ha
DROP COLUMN message;

ALTER TABLE test_ha
RENAME COLUMN message_v2 TO message;

COMMIT;
