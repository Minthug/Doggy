-- 초기 Hibernate DB에도 V1의 개인 기록 삭제 규칙을 적용한다.
DO $$
DECLARE fk RECORD;
BEGIN
    FOR fk IN
        SELECT c.conrelid::regclass AS relation, c.conname, pg_get_constraintdef(c.oid) AS definition, expected.action
        FROM pg_constraint c
        JOIN (VALUES
            ('user_auth'::regclass, 'users'::regclass, 'CASCADE'),
            ('dogs'::regclass, 'users'::regclass, 'CASCADE'),
            ('dogs'::regclass, 'households'::regclass, 'SET NULL'),
            ('household_members'::regclass, 'users'::regclass, 'CASCADE'),
            ('household_members'::regclass, 'households'::regclass, 'CASCADE'),
            ('dog_favorites'::regclass, 'users'::regclass, 'CASCADE'),
            ('dog_favorites'::regclass, 'dogs'::regclass, 'CASCADE'),
            ('dog_warnings'::regclass, 'dogs'::regclass, 'CASCADE'),
            ('walk_sessions'::regclass, 'users'::regclass, 'CASCADE'),
            ('walk_points'::regclass, 'walk_sessions'::regclass, 'CASCADE'),
            ('walk_locations'::regclass, 'walk_sessions'::regclass, 'CASCADE'),
            ('walk_session_dogs'::regclass, 'walk_sessions'::regclass, 'CASCADE'),
            ('walk_session_dogs'::regclass, 'dogs'::regclass, 'CASCADE'),
            ('walk_route_likes'::regclass, 'users'::regclass, 'CASCADE'),
            ('walk_route_likes'::regclass, 'walk_sessions'::regclass, 'CASCADE'),
            ('walk_route_bookmarks'::regclass, 'users'::regclass, 'CASCADE'),
            ('walk_route_bookmarks'::regclass, 'walk_sessions'::regclass, 'CASCADE'),
            ('walk_route_tags'::regclass, 'walk_sessions'::regclass, 'CASCADE'),
            ('place_votes'::regclass, 'users'::regclass, 'CASCADE'),
            ('push_settings'::regclass, 'users'::regclass, 'CASCADE')
        ) expected(source, target, action) ON c.conrelid = expected.source AND c.confrelid = expected.target
        WHERE c.contype = 'f' AND c.confdeltype = 'a'
    LOOP
        EXECUTE format('ALTER TABLE %s DROP CONSTRAINT %I', fk.relation, fk.conname);
        EXECUTE format('ALTER TABLE %s ADD CONSTRAINT %I %s', fk.relation, fk.conname,
            regexp_replace(fk.definition, '(REFERENCES [^(]+\([^)]*\))', '\1 ON DELETE ' || fk.action));
    END LOOP;
END $$;
