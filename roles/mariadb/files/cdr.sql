-- Table des CDR (Call Detail Records) : une ligne par appel.
-- Remplie par Asterisk (module cdr_adaptive_odbc) : chaque colonne porte le
-- nom d'un champ CDR d'Asterisk ; « calldate » reçoit l'heure de début d'appel.
CREATE TABLE IF NOT EXISTS cdr (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  calldate    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  clid        VARCHAR(80)  NOT NULL DEFAULT '',
  src         VARCHAR(80)  NOT NULL DEFAULT '',
  dst         VARCHAR(80)  NOT NULL DEFAULT '',
  dcontext    VARCHAR(80)  NOT NULL DEFAULT '',
  channel     VARCHAR(80)  NOT NULL DEFAULT '',
  dstchannel  VARCHAR(80)  NOT NULL DEFAULT '',
  lastapp     VARCHAR(80)  NOT NULL DEFAULT '',
  lastdata    VARCHAR(80)  NOT NULL DEFAULT '',
  duration    INT          NOT NULL DEFAULT 0,
  billsec     INT          NOT NULL DEFAULT 0,
  disposition VARCHAR(45)  NOT NULL DEFAULT '',
  amaflags    VARCHAR(20)  NOT NULL DEFAULT '',
  accountcode VARCHAR(80)  NOT NULL DEFAULT '',
  uniqueid    VARCHAR(150) NOT NULL DEFAULT '',
  userfield   VARCHAR(255) NOT NULL DEFAULT '',
  peeraccount VARCHAR(80)  NOT NULL DEFAULT '',
  linkedid    VARCHAR(150) NOT NULL DEFAULT '',
  sequence    INT          NOT NULL DEFAULT 0,
  PRIMARY KEY (id),
  KEY idx_calldate (calldate),
  KEY idx_src (src),
  KEY idx_dst (dst),
  KEY idx_userfield (userfield)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
