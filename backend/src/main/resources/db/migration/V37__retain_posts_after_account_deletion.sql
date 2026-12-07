ALTER TABLE community_posts ALTER COLUMN user_id DROP NOT NULL;

-- 초기 Hibernate DB와 Flyway DB의 외래키 이름이 다를 수 있다.
DO $$
DECLARE author_fk TEXT;
BEGIN
    FOR author_fk IN
        SELECT conname FROM pg_constraint
        WHERE conrelid = 'community_posts'::regclass
          AND confrelid = 'users'::regclass AND contype = 'f'
    LOOP
        EXECUTE format('ALTER TABLE community_posts DROP CONSTRAINT %I', author_fk);
    END LOOP;
END $$;

ALTER TABLE community_posts ADD CONSTRAINT fk_community_posts_author
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL;
