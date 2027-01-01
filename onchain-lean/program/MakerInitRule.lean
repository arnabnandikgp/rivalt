import MakerShapeCheck

namespace Program.MakerInitRule
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open Governance (asBytes)

structure Runtime where
  program : Key
  find : List Bytes → Option (Key × UInt8)
  slot : Nat
  rate : Nat

def part (ix : Bytes) (i n : Nat) := (ix.drop i).take n

def selector : Bytes := [175,218,251,18,91,19,194,103]

def bookSeeds (owner : Raw) (ix : Bytes) :=
  [[98,111,111,107],asBytes owner.account.key,part ix 8 32]

def priceSeeds (book : Raw) := [[112,114,105,99,101],asBytes book.account.key]

def terms (rt : Runtime) (ix : Bytes) :=
  let expiry := Wire.read ix 569 8
  let zero := Wire.read ix 537 32 == 0
  ix.take 8 == selector && 577 ≤ ix.length && Wire.read ix 8 32 != 0 &&
  Wire.read ix 40 32 != 0 && Wire.read ix 72 32 != 0 && MakerShapeCheck.shape ix 108 &&
  (if zero then expiry == 0 else rt.slot < expiry)

def bookData (who : Raw) (ix : Bytes) (bump : UInt8) :=
  bookTag ++ [1,bump] ++ asBytes who.account.key ++ part ix 40 64 ++ part ix 8 32 ++
    part ix 104 4 ++ part ix 537 40 ++ encode 8 1 ++ part ix 108 429

def priceData (book : Raw) (bump : UInt8) :=
  priceTag ++ [1,bump] ++ asBytes book.account.key ++ List.replicate 40 0

def configured (who book : Raw) (ix : Bytes) : Bytes :=
  [45,163,86,209,202,148,119,12,1] ++ asBytes book.account.key ++ part ix 40 64 ++
    part ix 8 32 ++ asBytes who.account.key ++ encode 8 1 ++ part ix 537 40 ++ part ix 108 429

def fresh (a : Raw) :=
  a.account.writable && a.account.program == 0 && !a.executable && a.data.isEmpty

def rent (rt : Runtime) (space : Nat) := (space+128) * rt.rate

def create (rt : Runtime) (ix : Bytes) (accounts : List Raw) (funds : List Nat) :
    Option (List Bytes × List Nat × List Bytes) := do
  let [owner,book,price,sys] := accounts | none
  let [balance,0,0,system] := funds | none
  guard (owner.signer && owner.account.writable && fresh book && fresh price &&
    sys.account.key == 0 && sys.executable)
  let (b,bb) ← rt.find (bookSeeds owner ix)
  let (p,pb) ← rt.find (priceSeeds book)
  guard (b == book.account.key && p == price.account.key && b != p &&
    owner.account.key != b && owner.account.key != p)
  let cost := rent rt 619 + rent rt 82
  guard (cost ≤ balance && (balance == cost || cost + rent rt 0 ≤ balance))
  guard (terms rt ix)
  return ([owner.data,bookData owner ix bb,priceData book pb,sys.data],
    [balance-cost,rent rt 619,rent rt 82,system],[configured owner book ix])

theorem lengths {ix : Bytes} (h : 577 ≤ ix.length) (who book : Raw) (bb pb : UInt8) :
    (bookData who ix bb).length = 619 ∧ (priceData book pb).length = 82 ∧
    (configured who book ix).length = 646 := by
  simp [bookData,bookTag,priceData,priceTag,configured,part,asBytes,width]
  omega

end Program.MakerInitRule
