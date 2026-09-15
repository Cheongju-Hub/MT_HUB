ALTER TABLE posts DROP CONSTRAINT ck_posts_category;
ALTER TABLE posts ADD CONSTRAINT ck_posts_category
    CHECK (category IN ('ACCOMMODATION', 'BUS', 'EQUIPMENT', 'CATERING', 'ETC'));

ALTER TABLE host_services DROP CONSTRAINT ck_host_services_category;
ALTER TABLE host_services ADD CONSTRAINT ck_host_services_category
    CHECK (category IN ('ACCOMMODATION', 'BUS', 'EQUIPMENT', 'CATERING', 'ETC'));
