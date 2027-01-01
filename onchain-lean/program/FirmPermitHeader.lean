import FirmLaneLookup

namespace Program.FirmPermitHeader
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u v post : SvmState} {p o a b c pid ix len count : Ptr}
  {owner reg cap book out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
variable {size disc : Ptr} {k : Key}

def Valid (reg : Raw) (k : Key) (size disc : Ptr) :=
  reg.account.program = k ∧
  reg.data.length = size.toNat ∧ reg.data.take 8 = encode 8 disc.toNat

theorem header (im : MakerHeader.Image s a reg) (id : Address.Stored s pid k)
    (min : 8 ≤ size.toNat) (t : SvmState) :
    FirmPublish.header a pid size disc s = .ok () t ↔ Valid reg k size disc ∧ t = s := by
  have fit := im.fit
  have len : reg.data.length = (UInt64.ofNat reg.data.length).toNat := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fit]
  have width : UInt64.ofNat reg.data.length = size ↔ reg.data.length = size.toNat := by
    rw [← UInt64.toNat_inj,← len]
  by_cases enough : reg.data.length = size.toNat
  · have eq := AccountImage.tagEq im.bytes (by omega) disc
    simp [FirmPublish.header,Owner.check,AccountView.dataLen,bind_ok_iff,requireNonDup_ok_iff,
      requireKeyEq_ok_iff,require_ok_iff,OwnerContext.one,Valid,
      im.info.marker,eq,AccountImage.keyEq im.info.program.bytes.data id.bytes.data,
      OwnerAdmission.readLength im.info _ len,enough,and_assoc]
  · simp [FirmPublish.header,Owner.check,AccountView.dataLen,bind_ok_iff,requireNonDup_ok_iff,
      requireKeyEq_ok_iff,require_ok_iff,OwnerContext.one,Valid,
      im.info.marker,OwnerAdmission.readLength im.info _ len,width,enough]

theorem both (ha : MakerHeader.Image s a reg) (hb : MakerHeader.Image s b cap)
    (id : Address.Stored s pid e.clearing) (t : SvmState) :
    FirmPublish.headers a b pid s = .ok () t ↔ FirmWriteRule.records e reg cap = true ∧ t = s := by
  have r := header (size := 215) (disc := 0x420dd5c7976ac4e7) ha id (by decide)
  have c := header (size := 191) (disc := 0x70a4844a5eb5c000) hb id (by decide)
  rw [FirmPublish.headers,bind_ok_iff]
  simp only [OwnerContext.one,r,FirmWriteRule.records,Bool.and_eq_true]
  have ra : Valid reg e.clearing 215 0x420dd5c7976ac4e7 ↔
      FirmWriteRule.record e reg 215 MakerExitRule.tag = true := by
    simp only [Valid,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq,and_assoc];rfl
  have ca : Valid cap e.clearing 191 0x70a4844a5eb5c000 ↔
      FirmWriteRule.record e cap 191 FirmWriteRule.laneTag = true := by
    simp only [Valid,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq,and_assoc];rfl
  constructor
  · rintro ⟨_,⟨x,rfl⟩,y⟩
    exact ⟨⟨ra.mp x,ca.mp ((c t).mp y).1⟩,((c t).mp y).2⟩
  rintro ⟨⟨x,y⟩,rfl⟩
  exact ⟨_,⟨ra.mpr x,rfl⟩,(c _).mpr ⟨ca.mpr y,rfl⟩⟩

theorem marker (ok : FirmPublish.header a pid size disc s = .ok () t) :
    s.mem a = ABI.nonDupMarker ∧ t = s := by
  simp only [FirmPublish.header,Owner.check,AccountView.dataLen,bind_ok_iff,
    requireNonDup_ok_iff,requireKeyEq_ok_iff,require_ok_iff,OwnerContext.one,loadU64,
    rawLoadU64,SvmStep.ok.injEq] at ok
  grind

theorem quiet (a pid size disc : Ptr) : BankTrace.Silent (FirmPublish.header a pid size disc) := by
  unfold FirmPublish.header
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => BankTrace.require _ _

end Program.FirmPermitHeader
