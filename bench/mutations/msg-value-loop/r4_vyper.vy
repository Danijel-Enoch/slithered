# pragma version 0.4.3

credit: public(HashMap[address, uint256])

@external
@payable
def credit_all(who: DynArray[address, 32]):
    for addr: address in who:
        self.credit[addr] += msg.value
