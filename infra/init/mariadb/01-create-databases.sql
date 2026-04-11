-- Shared Local Infrastructure: MariaDB — DB + 유저 생성만
-- 테이블 DDL은 각 BE 프로젝트에서 Flyway 등으로 관리
--
-- 새 프로젝트 추가 시: 여기에 CREATE DATABASE/USER 추가
-- 또는 루트 계정으로 직접 접속하여 수동 생성

CREATE DATABASE IF NOT EXISTS task_management CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'taskuser'@'%' IDENTIFIED BY 'taskpass';
GRANT ALL PRIVILEGES ON task_management.* TO 'taskuser'@'%';

CREATE DATABASE IF NOT EXISTS manman_market CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'manman'@'%' IDENTIFIED BY 'manman_dev';
GRANT ALL PRIVILEGES ON manman_market.* TO 'manman'@'%';

CREATE DATABASE IF NOT EXISTS erabot CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'erabot'@'%' IDENTIFIED BY 'erabot_dev';
GRANT ALL PRIVILEGES ON erabot.* TO 'erabot'@'%';

FLUSH PRIVILEGES;
