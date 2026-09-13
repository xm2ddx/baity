begin;
-- An index behind every foreign key (tools/fk-indexes.test.mjs keeps it that way).
--
-- Without one, each parent delete, cascade or set-null scans the whole child
-- table: purging an account walks every table that records created_by, and
-- deleting a task walks all expenses. Harmless with a few homes, a lock-holding
-- full scan with thousands. Currency codes are exempt (static, never deleted).
--
-- Plain CREATE INDEX inside the migration transaction is fine while tables are
-- small. On a large live table, build it CONCURRENTLY by hand first (see the
-- scaling plan in docs/BLUEPRINT.md); IF NOT EXISTS then makes this a no-op.
create index if not exists alerts_home_id_asset_id_fk_idx on public.alerts(home_id, asset_id);
create index if not exists alerts_home_id_task_id_fk_idx on public.alerts(home_id, task_id);
create index if not exists alerts_home_id_warranty_id_fk_idx on public.alerts(home_id, warranty_id);
create index if not exists asset_identifiers_created_by_fk_idx on public.asset_identifiers(created_by);
create index if not exists asset_identifiers_home_id_provenance_id_fk_idx on public.asset_identifiers(home_id, provenance_id);
create index if not exists asset_metadata_home_id_asset_id_fk_idx on public.asset_metadata(home_id, asset_id);
create index if not exists asset_metadata_updated_by_fk_idx on public.asset_metadata(updated_by);
create index if not exists assets_category_code_fk_idx on public.assets(category_code);
create index if not exists assets_created_by_fk_idx on public.assets(created_by);
create index if not exists assets_home_id_provenance_id_fk_idx on public.assets(home_id, provenance_id);
create index if not exists assets_home_id_replaced_by_id_fk_idx on public.assets(home_id, replaced_by_id);
create index if not exists consent_events_document_id_fk_idx on public.consent_events(document_id);
create index if not exists consent_events_home_id_fk_idx on public.consent_events(home_id);
create index if not exists consent_events_user_id_fk_idx on public.consent_events(user_id);
create index if not exists document_links_home_id_asset_id_fk_idx on public.document_links(home_id, asset_id);
create index if not exists document_links_home_id_document_id_fk_idx on public.document_links(home_id, document_id);
create index if not exists document_links_home_id_warranty_id_fk_idx on public.document_links(home_id, warranty_id);
create index if not exists documents_created_by_fk_idx on public.documents(created_by);
create index if not exists emergency_contacts_created_by_fk_idx on public.emergency_contacts(created_by);
create index if not exists emergency_information_home_id_insurance_document_id_fk_idx on public.emergency_information(home_id, insurance_document_id);
create index if not exists emergency_information_updated_by_fk_idx on public.emergency_information(updated_by);
create index if not exists evidence_sources_created_by_fk_idx on public.evidence_sources(created_by);
create index if not exists evidence_sources_home_id_document_id_fk_idx on public.evidence_sources(home_id, document_id);
create index if not exists expenses_created_by_fk_idx on public.expenses(created_by);
create index if not exists expenses_home_id_maintenance_event_id_fk_idx on public.expenses(home_id, maintenance_event_id);
create index if not exists export_jobs_home_id_report_id_fk_idx on public.export_jobs(home_id, report_id);
create index if not exists export_jobs_requested_by_fk_idx on public.export_jobs(requested_by);
create index if not exists health_score_components_home_id_snapshot_id_fk_idx on public.health_score_components(home_id, snapshot_id);
create index if not exists inspection_items_home_id_asset_id_fk_idx on public.inspection_items(home_id, asset_id);
create index if not exists inspection_items_home_id_room_id_fk_idx on public.inspection_items(home_id, room_id);
create index if not exists inspection_items_updated_by_fk_idx on public.inspection_items(updated_by);
create index if not exists inspection_media_created_by_fk_idx on public.inspection_media(created_by);
create index if not exists inspection_media_home_id_document_id_fk_idx on public.inspection_media(home_id, document_id);
create index if not exists inspection_media_home_id_report_id_item_id_fk_idx on public.inspection_media(home_id, report_id, item_id);
create index if not exists inspection_reports_creator_id_fk_idx on public.inspection_reports(creator_id);
create index if not exists inspection_reports_home_id_compared_report_id_fk_idx on public.inspection_reports(home_id, compared_report_id);
create index if not exists inspection_reports_home_id_corrects_report_id_fk_idx on public.inspection_reports(home_id, corrects_report_id);
create index if not exists maintenance_events_home_id_task_id_fk_idx on public.maintenance_events(home_id, task_id);
create index if not exists maintenance_events_performed_by_fk_idx on public.maintenance_events(performed_by);
create index if not exists maintenance_plans_created_by_fk_idx on public.maintenance_plans(created_by);
create index if not exists maintenance_plans_home_id_evidence_source_id_fk_idx on public.maintenance_plans(home_id, evidence_source_id);
create index if not exists maintenance_tasks_home_id_asset_id_fk_idx on public.maintenance_tasks(home_id, asset_id);
create index if not exists maintenance_tasks_home_id_plan_id_fk_idx on public.maintenance_tasks(home_id, plan_id);
create index if not exists notifications_home_id_alert_id_fk_idx on public.notifications(home_id, alert_id);
create index if not exists notifications_recipient_id_fk_idx on public.notifications(recipient_id);
create index if not exists home_invitations_invited_by_fk_idx on private.home_invitations(invited_by);
create index if not exists member_resource_scopes_granted_by_fk_idx on private.member_resource_scopes(granted_by);
create index if not exists member_resource_scopes_home_id_asset_id_fk_idx on private.member_resource_scopes(home_id, asset_id);
create index if not exists member_resource_scopes_home_id_document_id_fk_idx on private.member_resource_scopes(home_id, document_id);
create index if not exists ownership_acceptances_user_id_fk_idx on private.ownership_acceptances(user_id);
create index if not exists reauth_challenges_actor_id_fk_idx on private.reauth_challenges(actor_id);
create index if not exists reauth_challenges_home_id_fk_idx on private.reauth_challenges(home_id);
create index if not exists reauth_challenges_target_user_id_fk_idx on private.reauth_challenges(target_user_id);
create index if not exists upload_intents_home_id_document_id_fk_idx on private.upload_intents(home_id, document_id);
create index if not exists rooms_created_by_fk_idx on public.rooms(created_by);
create index if not exists warranties_created_by_fk_idx on public.warranties(created_by);
create index if not exists warranties_home_id_provenance_id_fk_idx on public.warranties(home_id, provenance_id);
create index if not exists warranties_updated_by_fk_idx on public.warranties(updated_by);
create index if not exists warranties_verified_by_fk_idx on public.warranties(verified_by);
commit;
