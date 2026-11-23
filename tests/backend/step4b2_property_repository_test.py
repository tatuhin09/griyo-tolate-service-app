from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]

class Step4B2PropertyRepositoryContractTest(unittest.TestCase):
    def read(self, rel):
        return (ROOT / rel).read_text()

    def test_domain_model_has_no_firestore_dependency(self):
        text = self.read('lib/models/tolet_post.dart')
        self.assertNotIn('cloud_firestore', text)
        self.assertNotIn('GeoPoint', text)
        self.assertNotIn('FieldValue', text)
        self.assertNotIn(' is Timestamp', text)

    def test_repository_boundary_exists_and_defaults_to_firebase(self):
        interface = self.read('lib/core/property/property_repository.dart')
        selector = self.read('lib/core/property/property_repositories.dart')
        firebase = self.read('lib/core/property/firebase_property_repository.dart')
        self.assertIn('abstract interface class PropertyRepository', interface)
        self.assertIn("GRIYO_PROPERTY_BACKEND", selector)
        self.assertIn("defaultValue: 'firebase'", selector)
        self.assertIn('class FirebasePropertyRepository', firebase)

    def test_property_screens_do_not_query_posts_directly(self):
        for rel in [
            'lib/screens/add_post_screen.dart',
            'lib/screens/home_screen.dart',
            'lib/screens/search_screen.dart',
            'lib/screens/home_map_screen.dart',
        ]:
            text = self.read(rel)
            self.assertNotIn("collection('posts')", text, rel)
            self.assertIn('PropertyRepositories.current', text, rel)

    def test_profile_property_flow_uses_repository(self):
        profile = self.read('lib/screens/profile_screen.dart')
        service = self.read('lib/services/user_profile_service.dart')
        self.assertIn('PropertyRepositories.current.watchByOwner', profile)
        self.assertNotIn('UserProfileService.propertiesStream', profile)
        self.assertNotIn("collection('posts')", service)
        self.assertIn('PropertyRepositories.current.updateStatus', service)
        self.assertIn('PropertyRepositories.current.relist', service)

    def test_firebase_mapper_normalizes_backend_types(self):
        mapper = self.read('lib/core/property/firebase_property_mapper.dart')
        self.assertIn('Timestamp', mapper)
        self.assertIn('GeoPoint', mapper)
        self.assertIn('DateTime', mapper)
        self.assertIn("'latitude'", mapper)
        self.assertIn("'longitude'", mapper)

if __name__ == '__main__':
    unittest.main(verbosity=2)
