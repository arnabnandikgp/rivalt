import LaneCashFinalLogs

namespace Program.LaneCashEndInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open Governance (Env asBytes)
open CollectPoolLocator (Layout)
open LaneCashChain (Paid)
open LaneCashEvents (first last)
open LaneEndFrame (At)
open LaneCashRevisions (held)
open AccountView (dataPtr keyPtr)
open LaneCashMovementFields (Input)
open LaneCashWindow (Window)
open LaneCashProvision (Original)
open LaneCashMigrated (clear)
variable {s z : SvmState} {ctx r b j : Ptr} {a : Accounts} {rows : List Raw} {e : Env} {k : Key}
    {D : Layout} {plan : Plan} {req : Request} {out : Venue.Tick.Change} {ma pos lane : Ptr}

structure Order (ma pos lane b r : Ptr) : Prop where
  base : 0x400000000 ≤ (keyPtr ma).toNat
  actor : (keyPtr ma).toNat + 32 ≤ (dataPtr ma).toNat
  first : (dataPtr ma).toNat+1698 ≤ (keyPtr lane).toNat
  key : (keyPtr lane).toNat+32 ≤ (dataPtr lane).toNat
  second : (dataPtr lane).toNat+191 ≤ (keyPtr pos).toNat
  target : (keyPtr pos).toNat+32 ≤ (dataPtr pos).toNat
  third : (dataPtr pos).toNat+157 ≤ b.toNat
  last : b.toNat+76 ≤ r.toNat

structure Extra (s : SvmState) (ma pos lane b r : Ptr) (a : Accounts) : Prop where
  order : Order ma pos lane b r
  actor : BytesAt s (keyPtr ma) (asBytes a.margin.account.key)
  laneKey : BytesAt s (keyPtr lane) (asBytes a.lane.account.key)
  bookData : At s (dataPtr lane) 191 a.lane
  capacity : At s b 76 a.budget
  linked : key a.lane 46 = a.position.account.key
  room : 2944 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0

structure Input (D : Layout) (z s : SvmState) (ctx ma pos lane b r : Ptr)
    (a : Accounts) (rows : List Raw) (e : Env) (req : Request) (plan : Plan)
    (out : Venue.Tick.Change) : Prop where
  orig : Original D z ctx (dataPtr ma) (dataPtr pos) r (keyPtr pos) a
  win : Window D rows
  extra : Extra z ma pos lane b r a
  paid : Paid D z s ctx (dataPtr ma) (dataPtr pos) r a rows e req plan out

variable (h : Input D z s ctx ma pos lane b r a rows e req plan out)
include h

theorem clearAt (low : j.toNat < D.base) : clear D out j := by
  intro k mem
  obtain ⟨_,done⟩ := h.paid.effects
  have size := done.pages k mem
  have above := D.low k (by omega)
  unfold inSpanNat
  omega

theorem held (j : Ptr) (ge : z.stackSp.toNat ≤ j.toNat)
    (off : j.toNat < ctx.toNat+32 ∨ ctx.toNat+472 ≤ j.toNat)
    (low : j.toNat < r.toNat)
    (left : j.toNat < (dataPtr ma).toNat ∨ (dataPtr ma).toNat+1698 ≤ j.toNat)
    (right : j.toNat < (dataPtr pos).toNat ∨ (dataPtr pos).toNat+157 ≤ j.toNat) :
    s.mem j = z.mem j := by
  have bound := h.orig.bounds.endAt
  exact h.paid.keep j ge ⟨off,left,right,by unfold inSpanNat;omega,
    LaneCashRetained.away h.paid.planOk h.win (by omega),clearAt h (by omega)⟩

theorem bookAt : At s (dataPtr lane) 191 a.lane := by
  have lo := h.orig.below
  have hi := h.orig.bounds.low
  obtain ⟨base,actor,first,lk,second,pk,third,last⟩ := h.extra.order
  obtain ⟨im,sz⟩ := h.extra.bookData
  refine ⟨FundEvent.move im ?_,sz⟩
  intro j ge lt
  rw [sz] at lt
  exact held h j (by omega) (by omega) (by omega) (by omega) (by omega)

end Program.LaneCashEndInput
