from decimal import Decimal, InvalidOperation


def parse_money(value):
    if value is None:
        raise ValueError("Valor vazio")
    text = str(value).strip().replace("R$", "").replace(" ", "")
    if "," in text:
        text = text.replace(".", "").replace(",", ".")
    try:
        amount = Decimal(text)
    except InvalidOperation as exc:
        raise ValueError("Valor invalido") from exc
    if not amount.is_finite() or amount < 0:
        raise ValueError("Valor invalido")
    return amount


def calculate_total(items, discount_percent="00.00%"):
    subtotal = sum(
        (parse_money(item[2]) * parse_money(item[3]) for item in items),
        Decimal("0"),
    )
    try:
        percent = Decimal(str(discount_percent).strip().replace("%", "").replace(",", "."))
    except InvalidOperation:
        percent = Decimal("0")
    if percent < 0:
        percent = Decimal("0")
    total = subtotal * (Decimal("1") - percent / Decimal("100"))
    return max(total, Decimal("0"))


def validate_cpf(value):
    cpf = "".join(character for character in str(value) if character.isdigit())
    if len(cpf) != 11 or cpf == cpf[0] * 11:
        return False

    for length in (9, 10):
        weighted_sum = sum(
            int(digit) * weight
            for digit, weight in zip(cpf[:length], range(length + 1, 1, -1))
        )
        remainder = (weighted_sum * 10) % 11
        check_digit = 0 if remainder == 10 else remainder
        if int(cpf[length]) != check_digit:
            return False
    return True
