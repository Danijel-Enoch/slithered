# pragma version 0.4.3

bal: public(HashMap[address, uint256])

@external
def withdraw():
    amt: uint256 = self.bal[msg.sender]
    raw_call(msg.sender, b"", value=amt)
    self.bal[msg.sender] = 0
