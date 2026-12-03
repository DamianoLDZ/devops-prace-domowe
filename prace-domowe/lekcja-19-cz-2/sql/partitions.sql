CREATE TABLE IF NOT EXISTS event_log (
    event_id BIGINT GENERATED ALWAYS AS IDENTITY,
    event_time TIMESTAMPTZ NOT NULL,
    event_type TEXT NOT NULL,
    payload JSONB,
    PRIMARY KEY (event_id, event_time)
) PARTITION BY RANGE (event_time);

CREATE OR REPLACE FUNCTION create_event_partition(target_date DATE)
RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    partition_start DATE := date_trunc('month', target_date)::DATE;
    partition_end DATE := (date_trunc('month', target_date) + INTERVAL '1 month')::DATE;
    partition_name TEXT;
BEGIN
    partition_name := 'event_log_' || to_char(partition_start, 'YYYY_MM');

    EXECUTE format(
        'CREATE TABLE IF NOT EXISTS public.%I PARTITION OF public.event_log
         FOR VALUES FROM (%L) TO (%L)',
        partition_name,
        partition_start,
        partition_end
    );
END;
$$;

CREATE OR REPLACE FUNCTION maintain_event_partitions()
RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    month_offset INTEGER;
BEGIN
    FOR month_offset IN 0..2 LOOP
        PERFORM create_event_partition(
            (date_trunc('month', CURRENT_DATE) + (month_offset || ' months')::INTERVAL)::DATE
        );
    END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION drop_old_event_partitions()
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
    partition_record RECORD;
    dropped_count INTEGER := 0;
    retention_limit DATE := (date_trunc('month', CURRENT_DATE) - INTERVAL '12 months')::DATE;
BEGIN
    FOR partition_record IN
        SELECT child.relname AS partition_name
        FROM pg_inherits
        JOIN pg_class parent ON pg_inherits.inhparent = parent.oid
        JOIN pg_class child ON pg_inherits.inhrelid = child.oid
        WHERE parent.relname = 'event_log'
    LOOP
        IF to_date(
            substring(partition_record.partition_name FROM 'event_log_(\d{4}_\d{2})'),
            'YYYY_MM'
        ) < retention_limit THEN
            EXECUTE format('DROP TABLE public.%I', partition_record.partition_name);
            dropped_count := dropped_count + 1;
        END IF;
    END LOOP;

    RETURN dropped_count;
END;
$$;

ALTER FUNCTION create_event_partition(DATE) OWNER TO postgres;
ALTER FUNCTION create_event_partition(DATE) SECURITY DEFINER;
ALTER FUNCTION create_event_partition(DATE) SET search_path = pg_catalog, public;

ALTER FUNCTION maintain_event_partitions() OWNER TO postgres;
ALTER FUNCTION maintain_event_partitions() SECURITY DEFINER;
ALTER FUNCTION maintain_event_partitions() SET search_path = pg_catalog, public;

ALTER FUNCTION drop_old_event_partitions() OWNER TO postgres;
ALTER FUNCTION drop_old_event_partitions() SECURITY DEFINER;
ALTER FUNCTION drop_old_event_partitions() SET search_path = pg_catalog, public;

SELECT maintain_event_partitions();
