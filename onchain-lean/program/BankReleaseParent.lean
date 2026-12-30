import BankReleaseAfter

namespace Program.BankReleaseParent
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

open BankReleaseAfter
open BankReleaseRun (units)
variable {dest right : Ptr} {y' : SvmState}

theorem preserved (input : After z p xs ctx a v) (off : ¬ Active a v)
    (op : Tick.after ctx (recAt p xs) (pp p xs) (riskAt p xs) left z = .ok () post) :
    traceOf post = traceOf z ∧ ∀ j : Ptr, ctx.toNat+432 ≤ j.toNat → post.mem j = z.mem j := by
  obtain ⟨go,w,made,_⟩ := (TickAfter.decision input).mp op
  have inactive : orders a.pos = true ∨ v.leg.q = 0 := by unfold Active at off;grind
  rw [TickAfter.noPage input go made inactive] at op
  split at op
  · contradiction
  cases op
  have mem := updated input.pos input.widthOk input.prepared
  obtain ⟨_,k,fr⟩ := classification ((TickMemberImage.decision mem left).2.2.1 _ made)
  have low := input.pos.above
  have high := input.pos.below
  have hi := (pp p xs).toNat_lt
  have ptr : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  exact ⟨fr.quiet,fun j ge => fr.keep j (by omega) (.inr (by omega))⟩

theorem inputs (h : BankReleaseGuard.Service s p xs len e keys addr)
    (ready : Ready s p xs len e keys) (prep : Prepared s t u p xs len ctx e addr v)
    (off : ¬ Active (rows s p xs) v) (op : old p xs ctx u = .ok () z) :
    ReleaseBalance.Inputs t z (layout p xs len) ctx (rows s p xs).pos (rows s p xs).margin v := by
  have input := BankReleaseMember.checked h.toMarket ready prep h.roomMember (h.width ready)
  have f := BankReleaseAfter.inactive input off op
  have pay := settled prep input op f
  have afterTick := (nextInputs h ready prep f h.roomMember).1
  have sh := ready.2.2.2.1
  have im := images h.wire h.id ready.1.1 sh (h.passive sh)
  have bank := signed prep f
  have top := prep.initial.frame.level
  rw [prep.initial.level] at top
  have high := im.margin.above
  refine ⟨(after im.pos bank).bytes,im.ps,im.ms,pay.ready,pay.totals,?_⟩
  intro left y' done
  have keep := (preserved (left := left) afterTick off done).2
  exact FundEvent.move (after im.margin bank).bytes (fun j ge _ => keep j (by omega))

theorem decision (h : BankReleaseGuard.Service s p xs len e keys addr)
    (ready : Ready s p xs len e keys) (prep : Prepared s t u p xs len ctx e addr v)
    (off : ¬ Active (rows s p xs) v) (op : old p xs ctx u = .ok () z) :
    let n := units s p xs len
    let b := layout p xs len
    let a := rows s p xs
    ReleaseSigned.entry p s = .ok () post ↔
      ∃ left right y, ReleaseBalance.payment a.pos a.margin n v =
        some ⟨left,right,ReleasePayment.credit v⟩ ∧
        ReleaseBalance.after b ctx left z = .ok () y ∧
        ReleaseRoute.tail b ctx n left right y = .ok () post := by
  intro n b a
  have im := inputs h ready prep off op
  rw [(boundary h.toProfile ready).2,ReleaseRoute.execute,CollectSequence.bind prep.started,bind_ok_iff]
  constructor
  · rintro ⟨⟨l,r⟩,y,paid,last⟩
    obtain ⟨yes,next⟩ := (ReleaseBalance.agrees im).mp paid
    exact ⟨l,r,y,yes,next,last⟩
  · rintro ⟨l,r,y,yes,next,last⟩
    exact ⟨(l,r),y,(ReleaseBalance.agrees im).mpr ⟨yes,next⟩,last⟩

end Program.BankReleaseParent
