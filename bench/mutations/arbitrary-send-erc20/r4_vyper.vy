# pragma version 0.4.3
from ethereum.ercs import IERC20

token: public(IERC20)

@external
def pull(owner: address, a: uint256):
    ok: bool = extcall self.token.transferFrom(owner, self, a)
    assert ok
