
#!/usr/bin/env python3

"""
AHB-to-APB GPIO Controller Utility

Converts GPIO configuration into aligned 32-bit
AHB-Lite read/write transactions.
"""

import argparse

# GPIO register map
GPIO_DIR    = 0x00
GPIO_OUT    = 0x04
GPIO_IN     = 0x08
GPIO_SET    = 0x0C
GPIO_CLEAR  = 0x10
GPIO_TOGGLE = 0x14

DATA_WIDTH = 32
GPIO_WIDTH = 8


def validate_gpio_value(value, name):
    """Check that GPIO data fits within 8 bits."""
    if not 0 <= value <= 0xFF:
        raise ValueError(f"{name} must be between 0x00 and 0xFF")


def validate_address(address):
    """Check 32-bit word alignment."""
    if address % 4 != 0:
        raise ValueError(f"Unaligned address: {address:#x}")


def ahb_write(address, data):
    """Generate an AHB write transaction."""
    validate_address(address)
    validate_gpio_value(data, "Write data")

    return {
        "type": "WRITE",
        "address": address,
        "data": data
    }


def ahb_read(address):
    """Generate an AHB read transaction."""
    validate_address(address)

    return {
        "type": "READ",
        "address": address,
        "data": None
    }


def generate_transactions(dir_value, out_value,
                          set_mask, clear_mask,
                          toggle_mask=None):

    validate_gpio_value(dir_value, "DIR")
    validate_gpio_value(out_value, "OUT")
    validate_gpio_value(set_mask, "SET")
    validate_gpio_value(clear_mask, "CLEAR")

    transactions = []

    # Configure GPIO direction
    transactions.append(ahb_write(GPIO_DIR, dir_value))

    # Set initial output value
    transactions.append(ahb_write(GPIO_OUT, out_value))

    # Read GPIO input
    transactions.append(ahb_read(GPIO_IN))

    # Set selected output bits
    transactions.append(ahb_write(GPIO_SET, set_mask))

    # Clear selected output bits
    transactions.append(ahb_write(GPIO_CLEAR, clear_mask))

    # Optional bonus: toggle selected output bits
    if toggle_mask is not None:
        validate_gpio_value(toggle_mask, "TOGGLE")
        transactions.append(
            ahb_write(GPIO_TOGGLE, toggle_mask)
        )

    return transactions

def save_transactions(transactions):

    with open("software/gpio_transactions.txt", "w") as file:

        for txn in transactions:

            operation = 1 if txn["type"] == "WRITE" else 0
            address = txn["address"]
            data = txn["data"] if txn["data"] is not None else 0

            file.write(
                f"{operation} {address:08X} {data:08X}\n"
            )

    print("\nTransactions saved to software/gpio_transactions.txt")
    
def print_transactions(transactions):

    print("\nAHB-Lite GPIO Transaction Sequence")
    print("=" * 58)
    print(f"{'TYPE':<10} {'HADDR':<16} {'HWDATA':<16}")
    print("-" * 58)

    for txn in transactions:

        address = txn["address"]
        data = txn["data"]

        if txn["type"] == "WRITE":
            print(
                f"{'WRITE':<10} "
                f"0x{address:08X}   "
                f"0x{data:08X}"
            )
        else:
            print(
                f"{'READ':<10} "
                f"0x{address:08X}   "
                f"{'--------':<16}"
            )

    print("=" * 58)
    print(f"Total transactions: {len(transactions)}")


def main():

    parser = argparse.ArgumentParser(
        description="Generate AHB GPIO transactions"
    )

    parser.add_argument("--dir", type=lambda x: int(x, 0),
                        default=0x0F)

    parser.add_argument("--out", type=lambda x: int(x, 0),
                        default=0x05)

    parser.add_argument("--set", dest="set_mask",
                        type=lambda x: int(x, 0),
                        default=0x02)

    parser.add_argument("--clear", dest="clear_mask",
                        type=lambda x: int(x, 0),
                        default=0x01)

    parser.add_argument("--toggle", type=lambda x: int(x, 0),
                        default=None)

    args = parser.parse_args()

    try:
        transactions = generate_transactions(
            args.dir,
            args.out,
            args.set_mask,
            args.clear_mask,
            args.toggle
        )
        save_transactions(transactions)
        print_transactions(transactions)

    except ValueError as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
