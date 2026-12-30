import ProducerRegistration

namespace Program.ProducerAliases
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open ProducerRegistration (attempts run)
variable {rt : FirmWriteRule.Runtime} {msg : Bytes} {a : List Raw} {funds : List Nat}

/-- Only the first occurrence of an address carries a complete serialized header.
The two loader identities are read after the System instructions. -/
def early (a : List Raw) : Bool :=
  let keys := a.map (·.account.key)
  decide (keys.take 6).Nodup && match keys[8]? with
    | some id => !(keys.take 8).contains id
    | none => false

def calls (rt : FirmWriteRule.Runtime) (msg : Bytes) (a : List Raw) (funds : List Nat) :=
  if early a then attempts rt msg a funds else []

def result (rt : FirmWriteRule.Runtime) (msg : Bytes) (a : List Raw) (funds : List Nat) :=
  if (a.map (·.account.key)).Nodup then ProducerRegistration.run rt msg a funds else none

theorem unique (yes : (a.map (·.account.key)).Nodup) :
    result rt msg a funds = ProducerRegistration.run rt msg a funds := ite_eq_left yes

theorem duplicate (no : ¬ (a.map (·.account.key)).Nodup) :
    result rt msg a funds = none := ite_eq_right no

end Program.ProducerAliases
