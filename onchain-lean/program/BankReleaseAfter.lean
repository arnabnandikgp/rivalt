import BankReleaseCarry

namespace Program.BankReleaseAfter
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare TickMemberRead
variable {ctx width n : Ptr} {e : Governance.Env} {addr : RiskWire.Keys}
    {v : Portfolio.Row} {a : Accounts} {b : ReleaseRoute.Slots} {z : SvmState}

open BankReleaseMember TickMemberTag

open BankReleaseClass
open scoped Classical
variable {left : Ptr}

variable {depth : Nat} {tail : List Raw} {visits : List Key} {rec : Ptr}

open BankReleaseCarry

def After (z : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr)
    (a : Accounts) (v : Portfolio.Row) :=
  TickAfter.Inputs z ctx (recAt p xs) (pp p xs) (riskAt p xs) (stride a) a.pos v

def ReadyToPay (t z : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr)
    (a : Accounts) (v : Portfolio.Row) :=
  ReleaseSettle.Prepared t z ctx (pp p xs) (recAt p xs) (riskAt p xs)
    (word a.pos 45) (word a.pos 137) v

theorem settled (prep : Prepared s t u p xs len ctx e addr v)
    (input : Member u p xs ctx (rows s p xs) v) (op : old p xs ctx u = .ok () z)
    (f : Kept u z ctx depth) : ReadyToPay t z p xs ctx (rows s p xs) v := by
  have im := input.inputs.pos
  have above := im.above
  have start := im.below
  have endAt := im.bytes.fits
  have same : BytesAt z (pp p xs) (rows s p xs).pos.data :=
    FundEvent.move im.bytes (fun j lo _ => f.keep j (by omega) (.inr (by omega)) (.inr (by omega)))
  exact ⟨⟨u,prep.op,op⟩,BankReleaseCarry.totals f above (by omega) prep.totals,
    OwnerRead.wordAt same 45 (by rw [im.size];decide),OwnerRead.wordAt same 137 (by rw [im.size];decide)⟩

theorem nextInputs (h : BankReleaseGuard.Service s p xs len e keys addr)
    (ready : Ready s p xs len e keys) (prep : Prepared s t u p xs len ctx e addr v)
    (f : Kept u z ctx depth) (room : 1432+depth ≤ s.stackSp.toNat) :
    After z p xs ctx (rows s p xs) v ∧ BytesAt z (recAt p xs) (rows s p xs).exec.data ∧
    (stride (rows s p xs)).toNat = Wire.read (rows s p xs).risk.data 46 8 := by
  have input := BankReleaseMember.checked h.toMarket ready prep h.roomMember (h.width ready)
  have im := input.inputs.pos
  have above := im.above
  have top := im.below
  have endAt := im.bytes.fits
  have bank := signed prep f
  have level := bank.level
  have lev := f.level
  have sh := ready.2.2.2.1
  have orig := images h.wire h.id ready.1.1 sh (h.passive sh)
  exact ⟨⟨⟨(after orig.pos bank).bytes,im.size,im.leg,im.valid,by split at level <;> omega,by omega,top⟩,
    row f above (by omega) prep.step.data,
    OwnerRead.wordAt (after orig.risk bank).bytes 46 (by rw [orig.rs];decide),
    input.inputs.widthOk,input.inputs.sep,input.inputs.endRec⟩,
    (after orig.exec bank).bytes,input.width⟩

theorem inactive (input : Member u p xs ctx a v) (off : ¬ Active a v)
    (op : old p xs ctx u = .ok () z) : Kept u z ctx 0 := by
  obtain ⟨_,_,_,image,done⟩ := (BankReleaseClass.prior input).mp op
  rw [dite_eq_right off] at done
  cases done
  have cap := input.inputs.endRec
  have sep := input.inputs.sep
  apply retained _ (by omega)
  have f := image.2
  split at f
  · exact f.1
  · split at f
    · exact f.1
    · exact (off ⟨Bool.eq_false_iff.mpr (by assumption),by assumption⟩).elim

end Program.BankReleaseAfter
