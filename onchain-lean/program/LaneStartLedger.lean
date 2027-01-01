import LaneStartPosted

namespace Program.LaneStartLedger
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

open LaneStartFront (Prepared Full)
open LaneStartServices (Services rent)
open LaneStartScope (Scope retained later together)
open LaneStartWire (identities)
variable (h : Services s p len xs env addr) (many : 14 ≤ xs.length)
    (front : Prepared s p xs len env addr)
    (a : openPos p len xs s = .ok mb t) (b : openLane p len xs t = .ok rb u)
open LaneStartWire (Find)
open LaneStartFinish (Can Terms)
open LaneStartLate (Checks)
open LaneStartStore (Base model ip cap)
open LaneStartScope (Away)
open LaneStartEconomics (Valid)
open LaneStartSaved (Written)
open MakerDynamic (data)
open CreateBank (cost)
variable {find : Find} {n lots : Ptr}
open LaneStartTarget (Runtime)
variable (rt : Runtime s p len xs env addr find) (ok : late p len xs u = .ok () v)
    (out : Written s v post p xs (runtime s env addr) mb rb n lots)
open LaneStartImages (ids logs)

open ProducerRegistration (allocated)
open LaneEndWire (writeMargin writeBudget)
open LaneStartPosted (Posted)
def balances (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  [funds s (accPtr p xs 0),
    funds s (accPtr p xs 1),
    funds s (accPtr p xs 2),
    funds s (accPtr p xs 3),
    funds s (accPtr p xs 4),
    funds s (accPtr p xs 5),
    funds s (accPtr p xs 6),
    funds s (accPtr p xs 7),
    funds s (accPtr p xs 8),
    funds s (accPtr p xs 9),
    funds s (accPtr p xs 10),
    funds s (accPtr p xs 11),
    funds s (accPtr p xs 12),
    funds s (accPtr p xs 13)]

def ledger (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  [funds s (accPtr p xs 0),
    funds s (payer p xs) - (cost s 157 + cost s 191),
    funds s (accPtr p xs 2),
    funds s (accPtr p xs 3),
    funds s (accPtr p xs 4),
    funds s (accPtr p xs 5),
    funds s (accPtr p xs 6),
    cost s 157,
    cost s 191,
    funds s (accPtr p xs 9),
    funds s (accPtr p xs 10),
    funds s (accPtr p xs 11),
    funds s (accPtr p xs 12),
    funds s (accPtr p xs 13)]

abbrev slots (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  rows (row s p xs 0)
    (row s p xs 1)
    (row s p xs 2)
    (row s p xs 3)
    (row s p xs 4)
    (row s p xs 5)
    (row s p xs 6)
    (row s p xs 7)
    (row s p xs 8)
    (row s p xs 9)
    (row s p xs 10)
    (row s p xs 11)
    (row s p xs 12)
    (row s p xs 13) []

def images (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  rows (row s p xs 0)
    (row s p xs 1)
    (row s p xs 2)
    (row s p xs 3)
    (row post p xs 4)
    (row s p xs 5)
    (row post p xs 6)
    (BankRegWrite.image s post p xs 7 157)
    (BankRegWrite.image s post p xs 8 191)
    (row s p xs 9)
    (row s p xs 10)
    (row s p xs 11)
    (row s p xs 12)
    (row s p xs 13) []

def projected (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (rt : FirmWriteRule.Runtime) (mb rb : UInt8) (n lots : Ptr) :=
  let y := model s p xs n lots
  rows (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3)
    (writeMargin (row s p xs 4) y) (row s p xs 5) (writeBudget (row s p xs 6) y)
    (allocated rt (row s p xs 7) (ip s p xs mb n)) (allocated rt (row s p xs 8) (cap s p xs rb lots))
    (row s p xs 9) (row s p xs 10) (row s p xs 11) (row s p xs 12) (row s p xs 13) []

structure Receipt (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (runtime : FirmWriteRule.Runtime) (mb rb : UInt8) (n lots : Ptr) : Prop where
  scope : ∀ q, s.stackSp.toNat ≤ q.toNat → LaneStartPosted.OutsideWrites p xs q → post.mem q = s.mem q
  msize : post.readU64 (position p xs+ABI.accDataLenOffset) = 157
  rsize : post.readU64 (lane p xs+ABI.accDataLenOffset) = 191
  records : images s post p xs = projected s p xs runtime mb rb n lots
  money : balances post p xs = ledger s p xs
  emitted : post.logs = (OwnerTriple.logged s (logs s p xs runtime rb n lots)).logs

theorem readback {bs : Bytes} (img : BytesAt post (data (accPtr p xs i)) bs)
    (len : bs.length = (row s p xs i).data.length) :
    row post p xs i = {row s p xs i with data := bs} := by
  have read := BankWire.readback _ _ _ img
  rw [len,row,BankTable.size] at read
  unfold row BankTable.record BankWire.raw
  dsimp only
  rw [read]

include many front a b rt ok out

theorem received (valid : Valid (row s p xs 4) (row s p xs 6) n lots) :
    Receipt s post p xs (runtime s env addr) mb rb n lots := by
  have tab := rt.services.initial.tab
  have ctx := rent rt.services many front
  have m := (LaneStartRent.charge ctx a).2
  have r := (LaneStartRent.chargeBoth ctx a b).2
  have done := LaneStartPosted.posted many front a b rt ok out
  have base := LaneStartTarget.base many front a b
    (LaneStartTarget.lateResult many front a b rt ok).2 rt.services
  have widths := LaneStartStore.widths base mb rb n lots
  obtain ⟨ml,mc,mw⟩ := ProducerLedger.record (rt:=runtime s env addr) tab (i:=7) (by omega)
    done.positionHeader m out.images.pos widths.1
  obtain ⟨rl,rc,rw⟩ := ProducerLedger.record (rt:=runtime s env addr) tab (i:=8) (by omega)
    (done.headers 8 (by omega)) r out.images.dest widths.2
  refine ⟨done.scope,ml,rl,?_,?_,done.emitted⟩
  · have ms := (LaneStartFields.margin (LaneStartEconomics.hit valid) base.ms).1
    have bs := LaneStartEconomics.size (lots:=lots) base.bs
    have root := readback (i:=4) out.images.root (ms.trans base.ms.symm)
    have cap := readback (i:=6) out.images.limit (bs.trans base.bs.symm)
    rw [images,root,cap,mw,rw]
    rfl
  · have scope := LaneStartAfter.scope rt.services a b
    have same (i : Nat) (hi : i < xs.length) :
        funds post (accPtr p xs i) = funds u (accPtr p xs i) :=
      congrArg UInt64.toNat (BankFrame.word (done.headers i hi) (MakerInitRead.fit tab hi) 72 (by decide))
    have other (i : Nat) (hi : i < xs.length) (a : i ≠ 1) (b : i ≠ 7) (c : i ≠ 8) :=
      (same i hi).trans (retained tab many hi a b c scope).2
    have debit : funds post (accPtr p xs 1) = funds s (payer p xs) - (cost s 157 + cost s 191) :=
      (same 1 (by omega)).trans (r.debit.trans (Nat.sub_sub ..))
    rw [balances,ledger,mc,rc,debit,
      other 0 (by omega) (by decide) (by decide) (by decide),
      other 2 (by omega) (by decide) (by decide) (by decide),
      other 3 (by omega) (by decide) (by decide) (by decide),
      other 4 (by omega) (by decide) (by decide) (by decide),
      other 5 (by omega) (by decide) (by decide) (by decide),
      other 6 (by omega) (by decide) (by decide) (by decide),
      other 9 (by omega) (by decide) (by decide) (by decide),
      other 10 (by omega) (by decide) (by decide) (by decide),
      other 11 (by omega) (by decide) (by decide) (by decide),
      other 12 (by omega) (by decide) (by decide) (by decide),
      other 13 (by omega) (by decide) (by decide) (by decide)]

end Program.LaneStartLedger
