# pragma version 0.4.3

owner: public(address)

@external
def set_owner(n: address):
    assert tx.origin == self.owner, "auth"
    self.owner = n
