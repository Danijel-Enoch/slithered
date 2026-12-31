# pragma version 0.4.3

owner: public(address)

@external
def set_owner(n: address):
    self.owner = n
