from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
MIGRATION = ROOT / "supabase/migrations/202609170002_property_schema_hardening.sql"


class Step4B1PropertySchemaContractTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.sql = MIGRATION.read_text(encoding="utf-8").lower()

    def test_canonical_property_fields_replace_lossy_legacy_columns(self):
        for token in (
            "negotiation_mode text",
            "area_value numeric(12,2)",
            "area_unit text",
            "building_id text",
            "building_name text",
            "unit_number text",
            "floor_number text",
            "firebase_owner_uid text",
            "relisted_from uuid",
        ):
            self.assertIn(token, self.sql)

        self.assertIn("drop column negotiable", self.sql)
        self.assertIn("drop column area_sqft", self.sql)
        self.assertIn("rent_period in ('monthly', 'weekly', 'daily')", self.sql)
        self.assertIn(
            "negotiation_mode in ('not_specified', 'negotiable', 'fixed')",
            self.sql,
        )
        self.assertIn(
            "area_unit in ('sq_ft', 'sq_m', 'katha', 'shotok', 'bigha')",
            self.sql,
        )

    def test_property_reads_are_authenticated_only_and_delete_is_removed(self):
        self.assertIn(
            "revoke select on table public.property_listings from anon",
            self.sql,
        )
        self.assertIn("to authenticated\nusing (status = 'active')", self.sql)
        self.assertIn("drop policy if exists property_owner_delete", self.sql)
        self.assertIn(
            "revoke delete on table public.property_listings from authenticated",
            self.sql,
        )
        self.assertNotIn(
            "grant delete on table public.property_listings to authenticated",
            self.sql,
        )
        self.assertIn("from anon;\ngrant execute", self.sql)
        self.assertIn(
            ") to authenticated, service_role;",
            self.sql,
        )

    def test_server_owned_counters_have_database_controls(self):
        self.assertIn("private.refresh_property_save_count", self.sql)
        self.assertIn("property_save_count_after_insert", self.sql)
        self.assertIn("property_save_count_after_delete", self.sql)
        self.assertIn("public.record_property_view", self.sql)
        self.assertIn("set view_count = p.view_count + 1", self.sql)
        self.assertIn("p.owner_profile_id <> viewer_profile_id", self.sql)

    def test_terminal_statuses_cannot_be_reactivated_by_normal_clients(self):
        self.assertIn("private.guard_property_lifecycle", self.sql)
        self.assertIn("old.status in ('rented', 'archived')", self.sql)
        self.assertIn("new.status <> old.status", self.sql)
        self.assertIn("terminal property status cannot be changed", self.sql)

    def test_owner_compatibility_uid_is_server_derived(self):
        self.assertIn("private.sync_property_owner_compat", self.sql)
        self.assertIn("from private.profile_identities", self.sql)
        self.assertIn("new.firebase_owner_uid", self.sql)
        # Compatibility UID must never be in the authenticated insert/update grants.
        grant_region = self.sql.split("-- authenticated property column grants", 1)[1]
        grant_region = grant_region.split("-- row-level security", 1)[0]
        self.assertNotIn("firebase_owner_uid", grant_region)

    def test_nearby_rpc_is_active_only_and_not_anon_executable(self):
        self.assertIn("and p.status = 'active'", self.sql)
        self.assertIn(
            "revoke execute on function public.nearby_property_listings",
            self.sql,
        )
        self.assertIn("from anon", self.sql)


if __name__ == "__main__":
    unittest.main(verbosity=2)
