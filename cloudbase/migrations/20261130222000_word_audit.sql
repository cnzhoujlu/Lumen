-- Audit every change to the reviewed word list. The list itself is managed by a
-- backend task (source + licence + reviewer), never by the app.

CREATE OR REPLACE FUNCTION lumen_audit_word_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    INSERT INTO lumen_audit_log (owner_id, action, detail)
    VALUES (
        coalesce(auth.uid(), 'system'),
        'banned_word_change',
        jsonb_build_object(
            'op', TG_OP,
            'word', coalesce(NEW.word, OLD.word)
        )
    );
    RETURN coalesce(NEW, OLD);
END;
$$;

DROP TRIGGER IF EXISTS lumen_banned_words_audit ON lumen_banned_words;
CREATE TRIGGER lumen_banned_words_audit
AFTER INSERT OR UPDATE OR DELETE ON lumen_banned_words
FOR EACH ROW EXECUTE FUNCTION lumen_audit_word_change();
