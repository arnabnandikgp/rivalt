import PackedStart
import StartRights

namespace Program.PackedRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row Active)
open OrderRights (Claim reserved)
open Governance (field asBytes)

def offset (i : Nat) := 109 + 390*i

def orderId (page : Raw) (i : Nat) := word page (offset i + 42)

def candidates (page : Raw) (i : Nat) := read page.data (offset i + 197) 4

def terms (page : Raw) (i : Nat) := offset i + 201 + candidates page i * 44

def claim (page : Raw) (i : Nat) : Claim :=
  let j := terms page i
  ⟨orderId page i,(word page (j+40)).toNat + (word page (j+48)).toNat⟩

abbrev codec (page : Raw) (i : Nat) :=
  let o := offset i
  field page o 8 = [125,151,65,43,90,207,190,104] ∧
    byte page (o+152) ≤ 1 ∧ byte page (o+153) ≤ 1 ∧ byte page (o+154) ≤ 1 ∧
    byte page (o+155) ≤ 1 ∧ candidates page i ≤ 3

abbrev belongs (page : Raw) (i : Nat) :=
  let o := offset i
  key page (o+10) = key page 10 ∧ key page (o+50) = key page 42 ∧
    byte page (o+8) = 7 ∧ byte page (o+9) = byte page 9 ∧
    64 ≤ (orderId page i).toNat ∧
    (orderId page i).toNat % 64 = (byte page 106).toNat * 16 + i

abbrev opened (page : Raw) (i : Nat) :=
  let j := terms page i
  byte page (j+56) = 1 ∧ 0 < word page (j+32) ∧
    word page (j+32) ≤ word page (j+16) ∧ word page (j+40) ≤ word page (j+24)

abbrev valid (page : Raw) (i : Nat) := codec page i ∧ belongs page i ∧ opened page i

def indices (page : Raw) := (List.range 16).filter (Active page).testBit

def claims (page : Raw) := (indices page).map (claim page)

abbrev explains (ip : Raw) (orders : List Claim) :=
  orders.length = read ip.data 145 4 ∧ reserved orders = (word ip 137).toNat

def pageSeeds (ma ip : Raw) (number : UInt8) : List Bytes :=
  [[111,114,100,101,114,115,95,118,49],asBytes ma.account.key,asBytes ip.account.key,[number]]

def positionSeeds (ma ip : Raw) : List Bytes :=
  [[105,115,111],asBytes ma.account.key,field ip 53 4,field ip 42 2,[byte ip 9]]

abbrev indexed (rt : StartRule.Runtime) (ma ip page : Raw) (number : UInt8) :=
  page.account.program = rt.env.program ∧ page.executable = false ∧ page.data.length = 6349 ∧
  page.data.take 8 = [110,16,26,69,189,219,27,203] ∧ byte page 8 = 1 ∧
  byte page 106 < 2 ∧ byte page 106 ≠ number ∧
  key page 10 = ma.account.key ∧ key page 42 = ip.account.key ∧
  rt.find (pageSeeds ma ip (byte page 106)) = some (page.account.key,byte page 9)

/-- The sibling must account for the existing book in both units.
A live order can contribute to count even at zero hold. -/
def reconciled (rt : StartRule.Runtime) (ma ip : Raw) (number : UInt8) : List Row → Bool
  | [] => decide (explains ip [])
  | [other] => decide (indexed rt ma ip other.raw number ∧
      (indices other.raw).all (fun j => decide (valid other.raw j)) = true ∧
      explains ip (claims other.raw))
  | _ => false

end Program.PackedRule
