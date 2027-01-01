import LaneStartRoute
import ProducerFront

namespace Program.LaneStartFront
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
open LaneStartRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open LaneStartPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}


open ProducerFront (Input image)

def Prepared (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) :=
  let e := (runtime s env addr).env
  let a := row s p xs
  (message s p xs len).take 8 = LaneStartWire.selector ∧
    (a 0).signer = true ∧ (a 1).signer = true ∧ (a 1).account.writable = true ∧
    FirmWriteRule.record e (a 2) 42 FirmWriteRule.cfgTag = true ∧
    FirmPermitHeader.Valid (a 3) e.clearing 215 0x420dd5c7976ac4e7 ∧
    MakerExitHeader.Valid (a 4) e.clearing 1698 0x30a1c450c38e1198 ∧
    FirmPermitHeader.Valid (a 5) e.clearing 83 0x9ac6e30037d5bedb ∧
    MakerExitHeader.Valid (a 6) e.clearing 76 0x462906f4ce9d4e28

abbrev Full (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) :=
  let a := row s p xs
  Front (runtime s env addr).env (a 0) (a 1) (a 2) (a 3) (a 4) (a 5) (a 6) (a 13) (message s p xs len)

theorem full : Full s p xs len env addr ↔ Prepared s p xs len env addr ∧
    (row s p xs 13).account.key = 0 ∧ (row s p xs 13).executable = true := by
  have rt : encode 8 (0x420dd5c7976ac4e7 : Ptr).toNat = MakerExitRule.tag := rfl
  have mt : encode 8 (0x30a1c450c38e1198 : Ptr).toNat = MakerExitRequest.marginTag := rfl
  have kt : encode 8 (0x9ac6e30037d5bedb : Ptr).toNat = LaneStartWire.marketTag := rfl
  have bt : encode 8 (0x462906f4ce9d4e28 : Ptr).toNat = LaneEndWire.budgetTag := rfl
  simp only [Full,Prepared,Front,LaneStartWire.headers,FirmWriteRule.record,MakerExitHeader.Valid,
    FirmPermitHeader.Valid,Bool.and_eq_true,beq_iff_eq,rt,mt,kt,bt,and_assoc]
  rfl

variable (h : Input s p xs len env) (many : 14 ≤ xs.length) (tag : Select s p len xs)
include h many tag

theorem checked (t : SvmState) : gate p len xs s = .ok () t ↔
    Prepared s p xs len env addr ∧ t = s := by
  have tab := h.tab
  have gov := BankTable.slot tab (i := 0) (by omega)
  have who := BankTable.slot tab (i := 1) (by omega)
  have id : Address.Stored s (program p xs len) (runtime s env addr).env.clearing := by
    change Address.Stored s _ env.runtime.clearing
    rw [← h.pid]
    exact (BankLayout.instruction h.tab.wire h.tab.below).2.2
  have cfg := FirmEnrollFront.cfgRecord (e := (runtime s env addr).env) (image h (i := 2) (by omega)) id
  have reg := FirmPermitHeader.header (size:=215) (disc:=0x420dd5c7976ac4e7)
    (image h (i:=3) (by omega)) id (by decide)
  have ma := MakerExitHeader.header (size:=1698) (disc:=0x30a1c450c38e1198)
    (image h (i:=4) (by omega)) id (BankTable.slot tab (by omega)).writable (by decide)
  have mk := FirmPermitHeader.header (size:=83) (disc:=0x9ac6e30037d5bedb)
    (image h (i:=5) (by omega)) id (by decide)
  have cap := MakerExitHeader.header (size:=76) (disc:=0x462906f4ce9d4e28)
    (image h (i:=6) (by omega)) id (BankTable.slot tab (by omega)).writable (by decide)
  have marker (i : Nat) (hi : i < xs.length) (err : Ptr) :
      requireNonDup (accPtr p xs i) err s = .ok () s :=
    (requireNonDup_ok_iff ..).mpr ⟨(BankTable.slot tab hi).info.marker,rfl⟩
  simp only [gate,LaneStart.headers,GovernRole.assoc,LaneStartRoute.gov,payer,LaneStartRoute.cfg,
    LaneStartRoute.reg,margin,market,budget,position,lane,system]
  rw [MakerClock.bind (marker 0 (by omega) 2040),MakerClock.bind (marker 1 (by omega) 2040)]
  simp only [bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,requireWritable_ok_iff,
    requireNonDup_ok_iff]
  constructor
  · rintro ⟨_,⟨a,rfl⟩,_,⟨b,rfl⟩,_,⟨c,rfl⟩,_,d,_,f,_,j,_,k,_,l,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,rfl⟩
    obtain ⟨d,rfl⟩ := (cfg _).mp d
    obtain ⟨f,rfl⟩ := (reg _).mp f
    obtain ⟨j,rfl⟩ := (ma _).mp j
    obtain ⟨k,rfl⟩ := (mk _).mp k
    obtain ⟨l,rfl⟩ := (cap _).mp l
    exact ⟨⟨tag.2,gov.signer.mp a,who.signer.mp b,who.writable.mp c,d,f,j,k,l⟩,rfl⟩
  · rintro ⟨⟨_,a,b,c,d,f,j,k,l⟩,rfl⟩
    exact ⟨_,⟨gov.signer.mpr a,rfl⟩,_,⟨who.signer.mpr b,rfl⟩,_,⟨who.writable.mpr c,rfl⟩,
      _,(cfg _).mpr ⟨d,rfl⟩,_,(reg _).mpr ⟨f,rfl⟩,_,(ma _).mpr ⟨j,rfl⟩,_,(mk _).mpr ⟨k,rfl⟩,
      _,(cap _).mpr ⟨l,rfl⟩,_,⟨(BankTable.slot tab (i:=7) (by omega)).info.marker,rfl⟩,
      _,⟨(BankTable.slot tab (i:=8) (by omega)).info.marker,rfl⟩,
      (BankTable.slot tab (i:=13) (by omega)).info.marker,rfl⟩

end Program.LaneStartFront
