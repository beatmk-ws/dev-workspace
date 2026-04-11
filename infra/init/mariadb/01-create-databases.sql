-- Shared Local Infrastructure: MariaDB 초기화
-- docker-entrypoint-initdb.d에 마운트되어 첫 실행 시 자동 실행
--
-- 각 BE 프로젝트별 DB + 유저 생성
-- 접속 정보는 .env.example 참조

-- task-management-be
CREATE DATABASE IF NOT EXISTS task_management CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'taskuser'@'%' IDENTIFIED BY 'taskpass';
GRANT ALL PRIVILEGES ON task_management.* TO 'taskuser'@'%';

-- manman-market-be
CREATE DATABASE IF NOT EXISTS manman_market CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'manman'@'%' IDENTIFIED BY 'manman_dev';
GRANT ALL PRIVILEGES ON manman_market.* TO 'manman'@'%';

-- erabot-ai
CREATE DATABASE IF NOT EXISTS erabot CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'erabot'@'%' IDENTIFIED BY 'erabot_dev';
GRANT ALL PRIVILEGES ON erabot.* TO 'erabot'@'%';

FLUSH PRIVILEGES;
