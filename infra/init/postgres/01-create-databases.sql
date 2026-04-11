-- Shared Local Infrastructure: PostgreSQL — DB + 유저 생성만
-- 테이블 DDL은 각 BE 프로젝트에서 Flyway 등으로 관리
--
-- 새 프로젝트 추가 시: 여기에 CREATE USER/DATABASE 추가
-- 또는 루트 계정(postgres)으로 직접 접속하여 수동 생성

CREATE USER forensic WITH PASSWORD 'forensic_dev';
CREATE DATABASE forensic OWNER forensic;

CREATE USER sentinel WITH PASSWORD 'sentinel_dev';
CREATE DATABASE sentinel OWNER sentinel;

CREATE USER segan WITH PASSWORD 'segan_dev';
CREATE DATABASE segan OWNER segan;
