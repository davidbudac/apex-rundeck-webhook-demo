-- Run as SYS in the CDB root: creates schema DEMO, lets the database call Rundeck over HTTP,
-- and creates the APEX workspace DEMO with an APEX login DEMO.
--   @01_schema_workspace.sql <demo_schema_password> <demo_apex_password>
whenever sqlerror exit failure rollback
set verify off feedback off serveroutput on
alter session set container = FREEPDB1;

declare
  l_count pls_integer;
begin
  select count(*) into l_count from dba_users where username = 'DEMO';
  if l_count = 0 then
    execute immediate 'create user demo identified by "&1" default tablespace users quota unlimited on users';
    dbms_output.put_line('Created schema DEMO');
  else
    execute immediate 'alter user demo identified by "&1"';
    dbms_output.put_line('Schema DEMO exists (password reset)');
  end if;
end;
/

grant create session, create table, create view, create sequence, create procedure,
      create trigger, create type, create synonym, create job to demo;

-- Outbound HTTP to rundeck:4440, for DEMO and for the APEX engine schema (APEX_WEB_SERVICE runs as it).
declare
  l_apex_schema varchar2(128);
begin
  select schema into l_apex_schema from dba_registry where comp_id = 'APEX';
  for p in (select column_value as principal from table(sys.odcivarchar2list('DEMO', l_apex_schema))) loop
    dbms_network_acl_admin.append_host_ace(
      host       => 'rundeck',
      lower_port => 4440,
      upper_port => 4440,
      ace        => xs$ace_type(privilege_list => xs$name_list('connect', 'http'),
                                principal_name => p.principal,
                                principal_type => xs_acl.ptype_db));
  end loop;
  dbms_output.put_line('Granted HTTP to rundeck:4440 for DEMO and ' || l_apex_schema);
end;
/

declare
  l_count pls_integer;
begin
  select count(*) into l_count from apex_workspaces where workspace = 'DEMO';
  if l_count = 0 then
    apex_instance_admin.add_workspace(p_workspace => 'DEMO', p_primary_schema => 'DEMO');
    dbms_output.put_line('Created APEX workspace DEMO');
  else
    dbms_output.put_line('APEX workspace DEMO exists');
  end if;
  commit;
end;
/

declare
  l_count pls_integer;
begin
  apex_util.set_workspace('DEMO');
  select count(*) into l_count
    from apex_workspace_apex_users
   where workspace_name = 'DEMO' and user_name = 'DEMO';
  if l_count = 0 then
    apex_util.create_user(
      p_user_name                    => 'DEMO',
      p_web_password                 => '&2',
      p_email_address                => 'demo@example.com',
      p_developer_privs              => 'ADMIN:CREATE:DATA_LOADER:EDIT:HELP:MONITOR:SQL',
      p_default_schema               => 'DEMO',
      p_allow_access_to_schemas      => 'DEMO',
      p_change_password_on_first_use => 'N');
    dbms_output.put_line('Created APEX user DEMO in workspace DEMO');
  else
    dbms_output.put_line('APEX user DEMO exists');
  end if;
  commit;
end;
/
exit
