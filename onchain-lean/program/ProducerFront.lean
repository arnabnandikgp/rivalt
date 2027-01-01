import ProducerDomain

namespace Program.ProducerFront
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open ProducerRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open ProducerPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}

structure Input (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) : Prop where
  tab : Table s p xs len
  pid : BankWire.program s p xs len = env.runtime.clearing
  room : 160 ≤ s.stackSp.toNat

abbrev Prepared (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) :=
  Front (runtime s env addr).env (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3)
    (message s p xs len)

variable {q pid : Ptr} {domA : Raw} {e : FirmRule.Env}
theorem domainRecord (im : MakerHeader.Image s q domA) (id : Address.Stored s pid e.clearing)
    (t : SvmState) :
    FirmPublish.header q pid 82 0x1b7329923fe7bfa7 s = .ok () t ↔
    FirmWriteRule.record e domA 82 LaneEndWire.domainTag = true ∧ t = s := by
  rw [FirmPermitHeader.header im id (by decide)]
  simp only [FirmPermitHeader.Valid,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq,and_assoc]
  rfl


variable (h : Input s p xs len env) (many : 9 ≤ xs.length) (tag : Select s p len xs)
include h

theorem image (hi : i < xs.length) :
    MakerHeader.Image s (accPtr p xs i) (row s p xs i) := by
  have im := BankTable.slot h.tab hi
  exact ⟨im.info,Nat.le_trans h.tab.below im.high,im.data,by
    rw [row,BankTable.size];exact UInt64.toNat_lt _⟩

include many tag

theorem check (t : SvmState) : gate p len xs s = .ok () t ↔
    Prepared s p xs len env addr ∧ t = s := by
  have tab := h.tab
  have gov := BankTable.slot tab (i := 0) (by omega)
  have who := BankTable.slot tab (i := 1) (by omega)
  have id : Address.Stored s (program p xs len) (runtime s env addr).env.clearing := by
    change Address.Stored s _ env.runtime.clearing
    rw [← h.pid]
    exact (BankLayout.instruction h.tab.wire h.tab.below).2.2
  have cfg := FirmEnrollFront.cfgRecord (e := (runtime s env addr).env) (image h (i := 2) (by omega)) id
  have both := domainRecord (e := (runtime s env addr).env) (image h (i := 3) (by omega)) id
  have marker (i : Nat) (hi : i < xs.length) (err : Ptr) :
      requireNonDup (accPtr p xs i) err s = .ok () s :=
    (requireNonDup_ok_iff ..).mpr ⟨(BankTable.slot tab hi).info.marker,rfl⟩
  have all : ProducerEnroll.originals (ProducerRoute.gov p xs) (payer p xs) (ProducerRoute.cfg p xs)
      (dom p xs) (margin p xs) (reg p xs) (system p xs) s = .ok () s := by
    unfold ProducerEnroll.originals ProducerRoute.gov payer ProducerRoute.cfg dom margin reg system
    rw [MakerClock.bind (marker 0 (by omega) 2040),MakerClock.bind (marker 1 (by omega) 2040),
      MakerClock.bind (marker 4 (by omega) 2040),MakerClock.bind (marker 5 (by omega) 2040),
      MakerClock.bind (marker 2 (by omega) 2040),MakerClock.bind (marker 3 (by omega) Err.invalidAccountData)]
    exact marker 8 (by omega) 2007
  rw [gate,MakerClock.bind all]
  simp only [bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,requireWritable_ok_iff]
  constructor
  · rintro ⟨_,⟨a,rfl⟩,_,⟨b,rfl⟩,_,⟨c,rfl⟩,_,d,f⟩
    obtain ⟨d,rfl⟩ := (cfg _).mp d
    obtain ⟨f,rfl⟩ := (both _).mp f
    exact ⟨⟨tag.2,by rw [message,BankWire.length];exact tag.1,gov.signer.mp a,who.signer.mp b,who.writable.mp c,d,f⟩,rfl⟩
  · rintro ⟨⟨_,_,a,b,c,d,f⟩,rfl⟩
    exact ⟨_,⟨gov.signer.mpr a,rfl⟩,_,⟨who.signer.mpr b,rfl⟩,_,⟨who.writable.mpr c,rfl⟩,
      _,(cfg _).mpr ⟨d,rfl⟩,(both _).mpr ⟨f,rfl⟩⟩

end Program.ProducerFront
