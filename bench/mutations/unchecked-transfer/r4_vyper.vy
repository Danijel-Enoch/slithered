# pragma version 0.4.3
from ethereum.ercs import IERC20

token: public(IERC20)

@external
def pay(to: address, a: uint256):
    extcall self.token.transfer(to, a)
