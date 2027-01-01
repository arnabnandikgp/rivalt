import MakerUpdate
import BankTrace

namespace Program.MakerHeader
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic
open GovernInput GovernCheck
variable {pid n tag buf off : Ptr} {used : Nat} {k : Key}

structure Image (s : SvmState) (p : Ptr) (a : Raw) : Prop where
  info : OwnerAdmission.Meta s p a
  above : s.stackSp.toNat ≤ (data p).toNat
  bytes : BytesAt s (data p) a.data
  fit : a.data.length < 2^64

theorem later (h : Image s p a) (fr : Frame s t used) : Image t p a := by
  have le : t.stackSp.toNat ≤ s.stackSp.toNat := by have := fr.level;omega
  exact ⟨OwnerAdmission.metaAfter h.info (below fr) le,Nat.le_trans le h.above,
    OwnerScratch.keepInput h.bytes h.above (below fr),h.fit⟩

def Valid (a : Raw) (k : Key) (n tag : Ptr) :=
  a.account.program = k ∧ n.toNat ≤ a.data.length ∧ a.data.take 8 = encode 8 tag.toNat

theorem record (im : Image s p a) (id : Address.Stored s pid k)
    (min : 8 ≤ n.toNat) (t : SvmState) :
    MakerPublish.record p pid n tag s = .ok () t ↔ Valid a k n tag ∧ t = s := by
  have fit := im.fit
  have len : a.data.length = (UInt64.ofNat a.data.length).toNat := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fit]
  have size : UInt64.ofNat a.data.length ≥ n ↔ n.toNat ≤ a.data.length := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,← len]
  by_cases enough : n.toNat ≤ a.data.length
  · have eq := AccountImage.tagEq im.bytes (by omega) tag
    simp [MakerPublish.record,Owner.check,AccountView.dataLen,bind_ok_iff,requireNonDup_ok_iff,
      requireKeyEq_ok_iff,require_ok_iff,OwnerContext.one,Valid,im.info.marker,eq,
      AccountImage.keyEq im.info.program.bytes.data id.bytes.data,OwnerAdmission.readLength im.info _ len,
      size,enough,and_assoc]
  · simp [MakerPublish.record,Owner.check,AccountView.dataLen,bind_ok_iff,requireNonDup_ok_iff,
      requireKeyEq_ok_iff,require_ok_iff,OwnerContext.one,Valid,im.info.marker,
      OwnerAdmission.readLength im.info _ len,size,enough]

end Program.MakerHeader
