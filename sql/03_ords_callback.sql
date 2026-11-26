-- Run as DEMO: REST endpoint Rundeck's job calls to report progress.
--   POST /ords/demo/rd/requests/:id/status   header X-Callback-Secret, body {"status","execution_id","detail"}
whenever sqlerror exit failure rollback
set feedback off

begin
  ords.enable_schema(
    p_enabled             => true,
    p_schema              => 'DEMO',
    p_url_mapping_type    => 'BASE_PATH',
    p_url_mapping_pattern => 'demo',
    p_auto_rest_auth      => true);

  ords.define_module(p_module_name => 'rundeck.callback', p_base_path => '/rd/');
  ords.define_template(p_module_name => 'rundeck.callback', p_pattern => 'requests/:id/status');
  ords.define_handler(
    p_module_name => 'rundeck.callback',
    p_pattern     => 'requests/:id/status',
    p_method      => 'POST',
    p_source_type => ords.source_type_plsql,
    p_source      => q'[
begin
  :status_code := rd_webhook.handle_callback(
                    p_request_id => to_number(:id),
                    p_secret     => :callback_secret,
                    p_body       => :body_text);
end;]');
  ords.define_parameter(
    p_module_name        => 'rundeck.callback',
    p_pattern            => 'requests/:id/status',
    p_method             => 'POST',
    p_name               => 'X-Callback-Secret',
    p_bind_variable_name => 'callback_secret',
    p_source_type        => 'HEADER',
    p_param_type         => 'STRING',
    p_access_method      => 'IN');
  commit;
end;
/
exit
