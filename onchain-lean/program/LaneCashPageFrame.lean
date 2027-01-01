import LaneCashPageNames

namespace Program.LaneCashPageFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
open Governance (Env)
open CollectPoolLocator (Layout)
open LaneCashPageJournal (start stop)
open LaneCashLanding (Landed)
open LaneCashLiveFinish (Done)
open LaneCashPageNames (data)
variable {s t u : SvmState} {ctx r b cap j : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {raw old item : Raw} {k dest : Key} {D : Layout} {plan : Plan} {out : Venue.Tick.Change}

def Apart (D : Layout) :=
  ∀ k j, D.size k = 4393 → 0 < D.size j → k ≠ j →
    (D.ptr k).toNat+4393 ≤ (D.ptr j).toNat ∨ (D.ptr j).toNat+D.size j ≤ (D.ptr k).toNat

theorem large (sep : Apart D) : LaneCashLiveDirectory.Apart D := by
  intro k j one two ne
  have gap := sep k j one (by omega) ne
  rw [two] at gap
  exact gap

def Away (D : Layout) (old raw : Raw) (j : Ptr) :=
  ¬ inSpanNat (D.ptr old.account.key) 4393 j ∧ ¬ inSpanNat (D.ptr raw.account.key) 4393 j

def Free (ctx r j : Ptr) :=
  ¬ inSpanNat (ctx+328+19) 8 j ∧ ¬ inSpanNat r 124 j

variable (land : Landed D s t ctx r cap e a rows plan k dest old raw)
include land

theorem unchanged (done : Done t u ctx r cap a rows plan (start D a old) (stop D a plan raw) out)
    (ge : t.stackSp.toNat ≤ j.toNat) (away : Away D old raw j) (free : Free ctx r j) :
    u.mem j = t.mem j := by
  obtain ⟨_,_,post⟩ := done.receipt
  have one := land.context.old
  have two := land.context.dest
  exact post.keep j ge (BankReleasePreserved.inside (data land _ one).2 one.size one.off away.1)
    (BankReleasePreserved.inside (data land _ two).2 two.size two.off away.2) free.1 free.2

theorem fixed (before : j.toNat < D.base) : Away D old raw j := by
  have one : D.size old.account.key = 4393 := (data land _ land.context.old).1
  have two : D.size raw.account.key = 4393 := (data land _ land.context.dest).1
  have lo := D.low old.account.key (by omega)
  have hi := D.low raw.account.key (by omega)
  unfold Away inSpanNat
  omega

theorem other (sep : Apart D) (size : D.size item.account.key = item.data.length)
    (left : item.account.key ≠ old.account.key) (right : item.account.key ≠ raw.account.key)
    (lo : (D.ptr item.account.key).toNat ≤ j.toNat)
    (hi : j.toNat < (D.ptr item.account.key).toNat+item.data.length) :
    Away D old raw j := by
  have one : D.size old.account.key = 4393 := (data land _ land.context.old).1
  have two : D.size raw.account.key = 4393 := (data land _ land.context.dest).1
  have a := sep _ _ one (by omega) left.symm
  have b := sep _ _ two (by omega) right.symm
  unfold Away inSpanNat
  omega

end Program.LaneCashPageFrame
