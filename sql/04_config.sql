-- Run as DEMO: store the Rundeck settings the package reads.
--   @04_config.sql <rundeck_webhook_url> <callback_secret> <rundeck_ui_url>
whenever sqlerror exit failure rollback
set verify off feedback off

merge into app_config c
using (select 'RUNDECK_WEBHOOK_URL' name, '&1' value from dual union all
       select 'CALLBACK_SECRET',            '&2'       from dual union all
       select 'RUNDECK_UI_URL',             '&3'       from dual) s
on (c.name = s.name)
when matched then update set c.value = s.value
when not matched then insert (name, value) values (s.name, s.value);
commit;
exit
