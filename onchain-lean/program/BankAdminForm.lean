import BankAdminTrace

namespace Program.BankAdminForm
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankAdminCount
variable {e : Governance.Env}

/-! Separate account count, wire length and discriminator from
all account contents. This is the framing rule of the Lean entry. -/
def Framed (k : Nat) (len : Ptr) (ix : Bytes) :=
  (k = 4 ∧ len = 16 ∧ ix.take 8 = [36,223,162,98,168,209,75,151]) ∨
  (k = 5 ∧ len = 17 ∧ ix.take 8 = [101,175,83,107,200,141,155,182]) ∨
  (k = 5 ∧ len = 52 ∧ ix.take 8 = [235,252,189,200,118,201,5,252]) ∨
  (k = 6 ∧ len = 18 ∧ ix.take 8 = [82,251,31,123,11,149,198,159])

theorem contract {ix : Bytes} {as : List Raw} {out : GovernContract.Result}
    (size : ix.length = len.toNat) (rule : GovernContract.Contract e ix as out) :
    Framed as.length len ix := by
  rcases as with _|⟨g,_|⟨c,_|⟨d,_|⟨m,_|⟨u,_|⟨a,_|⟨b,tail⟩⟩⟩⟩⟩⟩⟩
  · contradiction
  · contradiction
  · contradiction
  · contradiction
  · obtain ⟨_,tag,sz,_⟩ := rule
    exact .inl ⟨rfl,UInt64.toNat_inj.mp (size.symm.trans sz),tag⟩
  · obtain ⟨_,_,req⟩ := rule
    rcases req with ⟨tag,sz,_⟩|⟨tag,sz,_⟩
    · exact .inr (.inl ⟨rfl,UInt64.toNat_inj.mp (size.symm.trans sz),tag⟩)
    · exact .inr (.inr (.inl ⟨rfl,UInt64.toNat_inj.mp (size.symm.trans sz),tag⟩))
  · obtain ⟨_,_,tag,sz,_⟩ := rule
    exact .inr (.inr (.inr ⟨rfl,UInt64.toNat_inj.mp (size.symm.trans sz),tag⟩))
  · contradiction

theorem host {out : GovernContract.Result}
    (ok : Governance.dispatch e (message s p xs len) (BankTable.records s p xs) = some out) :
    Framed xs.length len (message s p xs len) := by
  have form := contract (len := len) (length ..) ((GovernContract.all ..).mp ok)
  rw [BankTable.count] at form
  exact form

theorem five (h : BankGate.Market s p xs len e) (count : xs.length = 5)
    (ok : Govern.entry p s = .ok () t) :
    Framed xs.length len (message s p xs len) := by
  have link := BankGate.gate h
  obtain ⟨u,adm⟩ := GovernGate.passed link count ok
  have input := (GovernGate.images link adm).input
  obtain ⟨v,a,b⟩ := adm
  rw [marketReady link.serialized count a b] at ok
  split at ok
  · rename_i short
    have short := beq_iff_eq.mp short
    split at ok
    · rename_i tag
      right; left
      exact ⟨count,short,(AccountImage.tagEq input (by rw [link.length,short];decide)
        0xb69b8dc86b53af65).mp (beq_iff_eq.mp tag)⟩
    contradiction
  split at ok
  · rename_i guard
    obtain ⟨long,tag⟩ := Bool.and_eq_true _ _ |>.mp guard
    have long := beq_iff_eq.mp long
    right; right; left
    exact ⟨count,long,(AccountImage.tagEq input (by rw [link.length,long];decide)
      0xfc05c976c8bdfceb).mp (beq_iff_eq.mp tag)⟩
  contradiction

end Program.BankAdminForm
