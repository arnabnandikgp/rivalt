import BankSchemaRevision

namespace Program.BankAdminCodes
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open Governance GovernInput
variable {e : Governance.Env} {g c d m u a : Raw} {ix : Bytes}
    {gov cfg dom pid mp sp rp code : Ptr}
open BankSchema

open BankAuthority GovernEdit
variable (base : Base e (row s p xs 0) (row s p xs 1) (row s p xs 2))
    (err : Govern.entry p s = .err code t)
include base err

theorem role (h : BankAccess.Role s p xs len e)
    (known : BankSchemaRole.Known e (row s p xs 2) (row s p xs 3)) :
    code = BankSchemaRole.expected (row s p xs 1) (row s p xs 2) (row s p xs 3) :=
  BankSchemaRole.report (BankAccess.link h) base known err

variable (pair : Pair e (row s p xs 2) (row s p xs 3) (row s p xs 4))
include pair

theorem status (h : BankGate.Market s p xs len e) (wide : 17 ≤ len) (count : xs.length = 5)
    (tag : (message s p xs len).take 8 = [101,175,83,107,200,141,155,182]) :
    code = BankSchemaMarket.expected (row s p xs 1) (row s p xs 2) (row s p xs 3)
      (row s p xs 4) (statusAllowed (row s p xs 4) ((message s p xs len).take 17)) :=
  BankSchemaMarket.report (GovernGate.trim (BankGate.gate h) 17) base pair count err
    (GovernFive.status (GovernGate.trim (BankGate.gate h) 17) count
      (by rw [List.length_take,message,length,Nat.min_eq_left (show 17 ≤ len.toNat from UInt64.le_iff_toNat_le.mp wide)])
      (by rw [List.take_take];exact tag))

theorem configure (h : BankGate.Market s p xs len e) (wide : 52 ≤ len) (count : xs.length = 5)
    (tag : (message s p xs len).take 8 = [235,252,189,200,118,201,5,252]) :
    code = BankSchemaMarket.expected (row s p xs 1) (row s p xs 2) (row s p xs 3)
      (row s p xs 4) (configAllowed (row s p xs 4) ((message s p xs len).take 52)) :=
  BankSchemaMarket.report (GovernGate.trim (BankGate.gate h) 52) base pair count err
    (GovernFive.configure (GovernGate.trim (BankGate.gate h) 52) count
      (by rw [List.length_take,message,length,Nat.min_eq_left (show 52 ≤ len.toNat from UInt64.le_iff_toNat_le.mp wide)])
      (by rw [List.take_take];exact tag))

theorem maintenance (h : BankRisk.Risk s p xs len e)
    (known : BankSchemaRisk.Known e (row s p xs 2) (row s p xs 3) (row s p xs 5)) :
    code = BankSchemaRevision.expected (row s p xs 1) (row s p xs 2) (row s p xs 3)
      (row s p xs 4) (row s p xs 5) ((message s p xs len).take 18) :=
  BankSchemaRevision.report (BankRisk.link h) base pair known err

end Program.BankAdminCodes
