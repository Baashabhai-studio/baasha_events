-- FILE: sql/install.sql
-- Baasha Studio — baasha_events — the tables are also created on start with CREATE TABLE IF NOT EXISTS,
-- so importing this file by hand is optional.
-- JSON is stored as text (LONGTEXT) so the same file works on MySQL 5.7, MySQL 8 and MariaDB.

CREATE TABLE IF NOT EXISTS `baasha_events_defs` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `name` VARCHAR(64) NOT NULL DEFAULT '',
    `type` VARCHAR(32) NOT NULL DEFAULT '',
    `difficulty` VARCHAR(16) NOT NULL DEFAULT 'normal',
    `enabled` TINYINT(1) NOT NULL DEFAULT 1,
    `settings` LONGTEXT NULL,
    `points` LONGTEXT NULL,
    `created_by` VARCHAR(64) NOT NULL DEFAULT '',
    `updated_at` INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    KEY `type` (`type`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `baasha_events_schedule` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `day` TINYINT UNSIGNED NOT NULL DEFAULT 0,
    `time` VARCHAR(5) NOT NULL DEFAULT '20:00',
    `def_id` INT UNSIGNED NOT NULL DEFAULT 0,
    `enabled` TINYINT(1) NOT NULL DEFAULT 1,
    PRIMARY KEY (`id`),
    KEY `day` (`day`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `baasha_events_results` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `run_id` VARCHAR(48) NOT NULL DEFAULT '',
    `def_id` INT UNSIGNED NOT NULL DEFAULT 0,
    `type` VARCHAR(32) NOT NULL DEFAULT '',
    `license` VARCHAR(64) NOT NULL DEFAULT '',
    `char_name` VARCHAR(96) NOT NULL DEFAULT '',
    `place` INT NOT NULL DEFAULT 0,
    `team` VARCHAR(16) NOT NULL DEFAULT '',
    `time_ms` INT NOT NULL DEFAULT 0,
    `score` INT NOT NULL DEFAULT 0,
    `reward` LONGTEXT NULL,
    `xp` INT NOT NULL DEFAULT 0,
    `season` INT NOT NULL DEFAULT 0,
    `created_at` INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    KEY `license` (`license`),
    KEY `type_created` (`type`, `created_at`),
    KEY `season` (`season`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `baasha_events_players` (
    `license` VARCHAR(64) NOT NULL,
    `char_name` VARCHAR(96) NOT NULL DEFAULT '',
    `xp` INT NOT NULL DEFAULT 0,
    `level` INT NOT NULL DEFAULT 1,
    `season_points` INT NOT NULL DEFAULT 0,
    `season` INT NOT NULL DEFAULT 1,
    `streak_days` INT NOT NULL DEFAULT 0,
    `streak_last` DATE NULL,
    `badges` LONGTEXT NULL,
    `title` VARCHAR(48) NOT NULL DEFAULT '',
    `joined` INT NOT NULL DEFAULT 0,
    `wins` INT NOT NULL DEFAULT 0,
    `best` LONGTEXT NULL,
    `updated_at` INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`license`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `baasha_events_daily` (
    `license` VARCHAR(64) NOT NULL,
    `day` DATE NOT NULL,
    `money` INT NOT NULL DEFAULT 0,
    `items` INT NOT NULL DEFAULT 0,
    `playtime_min` INT NOT NULL DEFAULT 0,
    `playtime_paid` INT NOT NULL DEFAULT 0,
    `missions` LONGTEXT NULL,
    PRIMARY KEY (`license`, `day`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `baasha_events_return` (
    `license` VARCHAR(64) NOT NULL,
    `coords` LONGTEXT NULL,
    `expires_at` INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`license`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `baasha_events_settings` (
    `k` VARCHAR(48) NOT NULL,
    `v` LONGTEXT NULL,
    PRIMARY KEY (`k`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
