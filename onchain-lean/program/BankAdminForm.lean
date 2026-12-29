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
  (k = 4 ∧ 16 ≤ len ∧ ix.take 8 = [36,223,162,98,168,209,75,151]) ∨
  (k = 5 ∧ 17 ≤ len ∧ ix.take 8 = [101,175,83,107,200,141,155,182]) ∨
  (k = 5 ∧ 52 ≤ len ∧ ix.take 8 = [235,252,189,200,118,201,5,252]) ∨
  (k = 6 ∧ 18 ≤ len ∧ ix.take 8 = [82,251,31,123,11,149,198,159])

theorem contract {ix : Bytes} {as : List Raw} {out : GovernContract.Result}
    (size : ix.length = len.toNat) (rule : GovernContract.Contract e (GovernArgs.arguments ix) as out) :
    Framed as.length len ix := by
  have bound := GovernArgs.bounded ix
  have head := GovernArgs.selector ix
  rcases as with _|⟨g,_|⟨c,_|⟨d,_|⟨m,_|⟨u,_|⟨a,_|⟨b,tail⟩⟩⟩⟩⟩⟩⟩
  · contradiction
  · contradiction
  · contradiction
  · contradiction
  · obtain ⟨_,tag,sz,_⟩ := rule
    exact .inl ⟨rfl,by rw [UInt64.le_iff_toNat_le];change 16 ≤ len.toNat;omega,head.symm.trans tag⟩
  · obtain ⟨_,_,req⟩ := rule
    rcases req with ⟨tag,sz,_⟩|⟨tag,sz,_⟩
    · exact .inr (.inl ⟨rfl,by rw [UInt64.le_iff_toNat_le];change 17 ≤ len.toNat;omega,head.symm.trans tag⟩)
    · exact .inr (.inr (.inl ⟨rfl,by rw [UInt64.le_iff_toNat_le];change 52 ≤ len.toNat;omega,head.symm.trans tag⟩))
  · obtain ⟨_,_,tag,sz,_⟩ := rule
    exact .inr (.inr (.inr ⟨rfl,by rw [UInt64.le_iff_toNat_le];change 18 ≤ len.toNat;omega,head.symm.trans tag⟩))
  · contradiction

theorem host {out : GovernContract.Result}
    (ok : Governance.dispatch e (GovernArgs.arguments (message s p xs len)) (BankTable.records s p xs) = some out) :
    Framed xs.length len (message s p xs len) := by
  have form := contract (ix := message s p xs len) (len := len) (length ..) ((GovernContract.all ..).mp ok)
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
  · rename_i wide
    have size : 8 ≤ (message s p xs len).length := by
      rw [message,length]
      have : 17 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
      omega
    split at ok
    · rename_i tag
      exact .inr (.inl ⟨count,wide,(AccountImage.tagEq input size 0xb69b8dc86b53af65).mp tag⟩)
    split at ok
    · rename_i guard
      exact .inr (.inr (.inl ⟨count,guard.1,(AccountImage.tagEq input size 0xfc05c976c8bdfceb).mp guard.2⟩))
    contradiction
  contradiction

end Program.BankAdminForm
