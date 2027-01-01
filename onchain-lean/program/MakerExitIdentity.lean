import MakerExitHeader

namespace Program.MakerExitIdentity
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u : SvmState} {p o a b pid len count : Ptr}
  {owner reg m : Raw} {e : MakerExitRequest.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open MakerExitHeader

def Registration (owner reg m : Raw) :=
  key reg 78 = m.account.key ∧ key reg 46 = owner.account.key ∧
    byte reg 8 = 7 ∧ byte reg 214 = 1

def Margin (owner reg m : Raw) :=
  key m 42 = owner.account.key ∧ byte m 8 = 7 ∧ byte m 79 = 1 ∧ byte m 82 = 0 ∧
    key m 10 = key reg 14 ∧ Wire.read m.data 150 4 ≤ 16

theorem registration (ho : Address.Stored s (name o) owner.account.key)
    (ha : MakerHeader.Image s a reg) (hb : Address.Stored s (name b) m.account.key)
    (size : reg.data.length = 215) (t : SvmState) :
    checkReg o a b s = .ok () t ↔ Registration owner reg m ∧ t = s := by
  have own : AccountImage.KeyAt s (data a+46) (key reg 46) := AccountImage.asKey ha.bytes 46 (by omega)
  have ma : AccountImage.KeyAt s (data a+78) (key reg 78) := AccountImage.asKey ha.bytes 78 (by omega)
  have ver : s.mem (data a+8) = byte reg 8 := AccountImage.asByte ha.bytes 8 (by omega)
  have active : s.mem (data a+214) = byte reg 214 := AccountImage.asByte ha.bytes 214 (by omega)
  simp [Registration,checkReg,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,
    AccountImage.keyEq own ho.bytes.data,AccountImage.keyEq ma hb.bytes.data,ver,active,and_assoc]

theorem margin (ho : Address.Stored s (name o) owner.account.key)
    (ha : MakerHeader.Image s a reg) (hb : MakerHeader.Image s b m)
    (full : reg.data.length = 215) (size : m.data.length = 1698) (t : SvmState) :
    checkMargin o a b s = .ok () t ↔ Margin owner reg m ∧ t = s := by
  have own : AccountImage.KeyAt s (data b+42) (key m 42) := AccountImage.asKey hb.bytes 42 (by omega)
  have left : AccountImage.KeyAt s (data b+10) (key m 10) := AccountImage.asKey hb.bytes 10 (by omega)
  have right : AccountImage.KeyAt s (data a+14) (key reg 14) := AccountImage.asKey ha.bytes 14 (by omega)
  have ver : s.mem (data b+8) = byte m 8 := AccountImage.asByte hb.bytes 8 (by omega)
  have kind : s.mem (data b+79) = byte m 79 := AccountImage.asByte hb.bytes 79 (by omega)
  have live : s.mem (data b+82) = byte m 82 := AccountImage.asByte hb.bytes 82 (by omega)
  have slots : s.readU32 (data b+150) ≤ 16 ↔ Wire.read m.data 150 4 ≤ 16 := by
    rw [UInt32.le_iff_toNat_le,← OwnerImage.read32 hb.bytes 150 (by omega)];rfl
  simp [Margin,checkMargin,Owner.check,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,
    AccountImage.keyEq own ho.bytes.data,AccountImage.keyEq left right,ver,kind,live,and_assoc]
  intro _ _ _ _ _
  constructor
  · rintro ⟨rfl,h⟩;exact ⟨slots.mp h,rfl⟩
  · rintro ⟨h,rfl⟩;exact ⟨rfl,slots.mpr h⟩

end Program.MakerExitIdentity
