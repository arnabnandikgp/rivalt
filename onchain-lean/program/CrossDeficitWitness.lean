import CrossDeficitInput

namespace Program.CrossDeficitWitness
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open BankSlot (Slot)
open AdlPermitHeader (view)
variable {s t : SvmState} {p pid n tag : Ptr} {r : Row}

theorem accepted (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (h : Slot s p r.raw r.funds) (id : Address.Stored s pid rt.env.program)
    (min : 8 ≤ n.toNat) :
    CrossDeficitPortfolio.witness p pid n tag s = .ok () t ↔
      validWitness rt r n.toNat tag.toNat ∧ t = s := by
  have im := view low h
  have len : r.raw.data.length = (UInt64.ofNat r.raw.data.length).toNat := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt im.fit]
  have size : UInt64.ofNat r.raw.data.length = n ↔ r.raw.data.length = n.toNat := by
    rw [← UInt64.toNat_inj,← len]
  have flag : s.mem (p+ABI.accIsExecutableOffset) = 0 ↔ r.raw.executable = false := by
    simpa [SvmState.readU8] using not_congr h.executable
  by_cases enough : r.raw.data.length = n.toNat
  · have eq := AccountImage.tagEq im.bytes (by omega) tag
    simp [CrossDeficitPortfolio.witness,validWitness,AccountView.dataLen,AccountView.isExecutable,
      bind_ok_iff,requireKeyEq_ok_iff,require_ok_iff,OwnerContext.one,eq,
      AccountImage.keyEq im.info.program.bytes.data id.bytes.data,OwnerAdmission.readLength im.info _ len,
      flag,enough,and_assoc]
  · simp [CrossDeficitPortfolio.witness,validWitness,AccountView.dataLen,AccountView.isExecutable,
      bind_ok_iff,requireKeyEq_ok_iff,require_ok_iff,OwnerContext.one,
      OwnerAdmission.readLength im.info _ len,size,enough]

end Program.CrossDeficitWitness
