-- Shared Local Infrastructure: PostgreSQL 초기화
-- docker-entrypoint-initdb.d에 마운트되어 첫 실행 시 자동 실행
--
-- 각 BE 프로젝트별 DB + 유저 생성
-- 접속 정보는 .env.example 참조

-- cir-forensic-ai-be
CREATE USER forensic WITH PASSWORD 'forensic_dev';
CREATE DATABASE forensic OWNER forensic;

-- cir-pentest-ai-be
CREATE USER pentest WITH PASSWORD 'pentest_dev';
CREATE DATABASE pentest OWNER pentest;

-- segan-be
CREATE USER segan WITH PASSWORD 'segan_dev';
CREATE DATABASE segan OWNER segan;
