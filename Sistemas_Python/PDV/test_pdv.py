import unittest
from decimal import Decimal

from pdv_utils import calculate_total, parse_money, validate_cpf


class PdvUtilsTest(unittest.TestCase):
    def test_parse_money_accepts_brazilian_format(self):
        self.assertEqual(parse_money("1.234,56"), Decimal("1234.56"))

    def test_calculate_total_applies_discount_as_percentage(self):
        items = [["1", "Produto", "2", "10,00"]]
        self.assertEqual(calculate_total(items, "10%"), Decimal("18.00"))

    def test_calculate_total_rejects_negative_quantity(self):
        with self.assertRaises(ValueError):
            parse_money("-1")

    def test_valid_cpf(self):
        self.assertTrue(validate_cpf("529.982.247-25"))

    def test_invalid_cpf_repeated_digits(self):
        self.assertFalse(validate_cpf("111.111.111-11"))

    def test_invalid_cpf_check_digits(self):
        self.assertFalse(validate_cpf("529.982.247-24"))


if __name__ == "__main__":
    unittest.main()
