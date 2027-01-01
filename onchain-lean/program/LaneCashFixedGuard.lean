import LaneCashFixedLookup

namespace Program.LaneCashFixedGuard
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashHost (clearing)
open GovernInput (Frame keyAfter compose)
open GovernCheck (Spec combine before)
open BankTable (record)
open LaneCashSerial (fixedRows)
open LaneCashLocalChecks (margin active shard)
open LaneCashRuntime (Domain Risk)
open LaneCashRights (Required)
open LaneCashFixed (View slotAt raw flag)
open LaneCashFixedLookup (Passive)
variable {s t u : SvmState} {rt : LaneCashHost.Runtime}
    {p len pid b d reg o rec layout ma pos lane : Ptr} {xs : List SerializedAccSpec}
    {keys : Nat → Key} {i : Nat} {dom : Raw} {rr : Raw}

def first (o d ma lane pos rec pid : Ptr) : SolanaM Unit := do
  requireSigner o
  requireNonDup d 2040
  requireNonDup ma 2040
  requireNonDup lane 2040
  requireNonDup pos 2040
  requireNonDup rec 2040
  requireKeyEq (AccountView.ownerPtr d) pid Err.illegalOwner

def last (layout rec pid : Ptr) : SolanaM Unit := do
  requireNonDup layout 2040
  requireKeyEq (AccountView.ownerPtr layout) pid Err.illegalOwner
  requireWritable rec 2000
  requireKeyEq (AccountView.ownerPtr rec) pid Err.illegalOwner

def start (o d ma lane pos rec pid : Ptr) : SolanaM Unit := do
  first o d ma lane pos rec pid
  Create.domainRecord d pid

def finish (pos layout rec d pid : Ptr) : SolanaM Unit := do
  last layout rec pid
  Release.records pos layout rec d pid

theorem parts (o d reg ma lane pos b layout rec pid : Ptr) :
    LaneCashGuard.accounts o d reg ma lane pos b layout rec pid = (do
      start o d ma lane pos rec pid
      LaneCashMakerGuard.run o d reg ma lane pos b pid
      finish pos layout rec d pid : SolanaM Unit) := by
  simp only [start,first,finish,last,LaneCashMakerGuard.run,LaneCashMakerGuard.live,
    LaneCashBookGuard.tail,margin,active,shard,GovernRole.assoc]
  rfl

variable (v : View s p len pid xs (clearing rt))
include v

theorem initialCheck (t : SvmState) :
    first (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 3) (accPtr p xs 4)
      (accPtr p xs 5) (accPtr p xs 8) pid s = .ok () t ↔
    ((record s p xs 0).signer = true ∧ (record s p xs 1).account.program = (clearing rt).clearing) ∧
    t = s := by
  have who := slotAt v (i:=0) (by decide)
  have dom := slotAt v (i:=1) (by decide)
  have ma := slotAt v (i:=3) (by decide)
  have ln := slotAt v (i:=4) (by decide)
  have ps := slotAt v (i:=5) (by decide)
  have rr := slotAt v (i:=8) (by decide)
  simp only [first,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,requireNonDup_ok_iff,
    requireKeyEq_ok_iff]
  have keys := AccountImage.keyEq dom.info.program.bytes.data v.program.bytes.data
  have sig := who.signer
  have d0 := dom.info.marker
  have m0 := ma.info.marker
  have l0 := ln.info.marker
  have p0 := ps.info.marker
  have r0 := rr.info.marker
  grind only

theorem finalCheck (fr : Frame s t 640) (u : SvmState) :
    last (accPtr p xs 7) (accPtr p xs 8) pid t = .ok () u ↔
      ((record s p xs 7).account.program = (clearing rt).clearing ∧
       (record s p xs 8).account.writable = true ∧
       (record s p xs 8).account.program = (clearing rt).clearing) ∧ u = t := by
  have lay := raw v fr (i:=7) (by decide)
  have rr := raw v fr (i:=8) (by decide)
  have prog := keyAfter v.program fr
  simp only [last,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireWritable_ok_iff,
    requireKeyEq_ok_iff]
  have k1 := AccountImage.keyEq lay.info.program.bytes.data prog.bytes.data
  have k2 := AccountImage.keyEq rr.info.program.bytes.data prog.bytes.data
  have w := flag v fr (i:=8) (by decide)
  have l0 := lay.info.marker
  grind only

variable (svc : LaneCashFixedLookup.Services s p pid xs rt) (no : Passive s p xs)
include svc no

theorem beginning :
    Spec s (start (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 3) (accPtr p xs 4)
      (accPtr p xs 5) (accPtr p xs 8) pid s) 88
      ((record s p xs 0).signer = true ∧ Domain (clearing rt) (record s p xs 1)) := by
  apply GovernCheck.change (before (initialCheck v) (LaneCashFixedLookup.domain v svc no))
  simp only [Domain,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq]
  grind only

theorem ending (fr : Frame s t 640) (size : (record s p xs 5).data.length = 157) :
    Spec t (finish (accPtr p xs 5) (accPtr p xs 7) (accPtr p xs 8) (accPtr p xs 1) pid t) 184
      (Risk (clearing rt) (record s p xs 1) (record s p xs 5) (record s p xs 7)
        (record s p xs 8)) := by
  apply GovernCheck.change (before (finalCheck v fr) (LaneCashFixedLookup.riskSpec v svc no fr size))
  simp only [Risk,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq]
  grind only

def accounts (p pid : Ptr) (xs : List SerializedAccSpec) :=
  LaneCashGuard.accounts (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
    (accPtr p xs 4) (accPtr p xs 5) (accPtr p xs 6) (accPtr p xs 7) (accPtr p xs 8) pid

theorem spec (addresses : LaneCashBookGuard.Services s p pid xs (clearing rt)) :
    Spec s (accounts p pid xs s) 824 (LaneCashCurrent.authorized (clearing rt) (fixedRows s p xs)) := by
  rw [← LaneCashRights.equivalent v.distinct,Required,← and_assoc,accounts,parts]
  refine combine (b:=736) (beginning v svc no) ?_
  intro t _ f
  have maker := LaneCashMakerGuard.spec v addresses f
  refine combine (b:=184) maker ?_
  intro u op g
  obtain ⟨_,_,_,_,_,_,position,_⟩ := maker.iff.mp ⟨u,op⟩
  exact ending v svc no (compose f g) position.1.2.2.1

end Program.LaneCashFixedGuard
