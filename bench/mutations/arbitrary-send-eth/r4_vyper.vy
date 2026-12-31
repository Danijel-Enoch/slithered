# pragma version 0.4.3

@external
def pay(to: address, amt: uint256):
    send(to, amt)
