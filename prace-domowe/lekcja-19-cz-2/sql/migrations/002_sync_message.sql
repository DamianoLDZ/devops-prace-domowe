CREATE OR REPLACE FUNCTION sync_test_ha_message()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.message_v2 IS NULL THEN
        NEW.message_v2 := NEW.message;
    END IF;

    IF NEW.message IS DISTINCT FROM OLD.message
       AND NEW.message_v2 IS NOT DISTINCT FROM OLD.message_v2 THEN
        NEW.message_v2 := NEW.message;
    ELSIF NEW.message_v2 IS DISTINCT FROM OLD.message_v2 THEN
        NEW.message := NEW.message_v2;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER test_ha_message_sync
BEFORE INSERT OR UPDATE ON test_ha
FOR EACH ROW
EXECUTE FUNCTION sync_test_ha_message();
