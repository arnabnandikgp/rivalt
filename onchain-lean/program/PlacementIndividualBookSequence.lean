import PlacementIndividualBookFunds
import PlacementIndividualBookSource
import PlacementIndividualOutputReadback

namespace Program.PlacementIndividualBookSequence
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open PlacementIndividualBook (Input)
open PlacementIndividualBookDecision (Admitted)
open PlacementIndividualBookFunds (opening)
open PlacementIndividualOutputFunds (Funded funded)
open PlacementIndividualOutputHeader (row)
open PlacementPostingPrice (fee)
open PlaceBinding (generation)
open CrossApproval (revision)

variable {s t v : SvmState} {m r p ix k x prior total : Ptr} {i : Nat}
    {ma rec old : Raw} {raw msg : Bytes} {rt : StartRule.Runtime} {actor : Key} {done : Bool}

structure Ready (s : SvmState) (m r p ix k x : Ptr) (i : Nat) (ma rec old : Raw)
    (raw msg : Bytes) (rt : StartRule.Runtime) (actor : Key) (prior total : Ptr) : Prop where
  booking : Input s m r i ma rec raw
  sources : PlaceWritten.Sources s p k (r+10) x ix ma.account.key (key rec 10) actor msg
  order : FundBuffer.Source s p old.data
  owner : k.toNat+32 ≤ m.toNat
  signer : x.toNat+32 ≤ m.toNat
  after : r.toNat+124 ≤ p.toNat
  size : old.data.length = 390
  depth : 232 ≤ s.stackSp.toNat
  fmt : PlaceShape.Format msg false
  policy : PlaceTerms.Policy msg
  valid : IndividualIdentity.Identified rt ma.account.key old
  priorOk : IndividualPrior.Prior old (revision msg) (generation msg) (word ma 91) prior.toNat
  charge : Funded msg prior (total-prior-fee msg) total

theorem charge {cash : Ptr} {pre post : List Portfolio.Row} {leg : Portfolio.Row}
    {restricted : Bool} {cost next : Int} (im : BytesAt s ix msg) (fmt : PlaceShape.Format msg false)
    (quote : PlacementCharge.quote msg cash.toNat prior.toNat pre post leg restricted = some (cost,next)) :
    let amount := UInt64.ofNat next.toNat
    next = (amount.toNat : Int) ∧ cost = ((amount-prior-fee msg).toNat : Int) ∧
      Funded msg prior (amount-prior-fee msg) amount := by
  obtain ⟨_,_,_,up,_,hi⟩ := PlacementCharge.funded quote
  have eq : next = ((UInt64.ofNat next.toNat).toNat : Int) := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)];omega
  refine ⟨eq,?_⟩
  rw [eq] at quote
  exact funded im fmt (PlacementCharge.exactQuote.mp quote)

/-- The suffix of the actual portfolio instruction after the fee load. -/
def run (m r p ix k x : Ptr) (i : Nat) (ma old : Raw) (msg : Bytes)
    (prior total : Ptr) (done : Bool) : SolanaM Unit := do
  PlacementPosting.book m r (slot m i) (word ma 91-prior) (total-prior) total false (opening old) done
  PlacementOutput.write p ix k r x (word old 42) (generation msg) (revision msg+1)
    (total-prior-fee msg) total (byte old 9) false

def Posted (s t : SvmState) (m r p : Ptr) (i : Nat) (ma rec old : Raw) (raw msg : Bytes)
    (rt : StartRule.Runtime) (actor : Key) (prior total : Ptr) (done : Bool) :=
  ∃ v, PlacementIndividualBookFrame.Result s v m r i ma rec raw (word ma 91-prior)
    (total-prior) total (opening old) done ∧
    PlacementIndividualOutputReadback.Result v t p rt old
      (row old msg ma.account.key (key rec 10) actor (total-prior-fee msg))
      msg ma.account.key (key rec 10) actor prior (total-prior-fee msg) total

variable (h : Ready s m r p ix k x i ma rec old raw msg rt actor prior total)
include h

theorem commit (yes : Admitted ma rec raw (word ma 91-prior) (total-prior) (opening old) done) :
    ∃ t, run m r p ix k x i ma old msg prior total done s = .ok () t ∧
      Posted s t m r p i ma rec old raw msg rt actor prior total done := by
  obtain ⟨u,book,booked⟩ := PlacementIndividualBookResult.commit h.booking yes total
  obtain ⟨src,order⟩ := PlacementIndividualBookSource.writer h.booking booked h.sources h.order
    h.owner h.signer h.after
  have high := h.booking.room.low
  have sep := h.booking.apart
  have after := h.after
  obtain ⟨t,op,out⟩ := PlacementIndividualOutput.persist src order h.size (by omega) h.fmt h.policy
    (by rw [booked.level];exact h.depth) (word old 42) (generation msg) (revision msg+1)
    (total-prior-fee msg) total (byte old 9)
  exact ⟨t,by rw [run,CollectSequence.bind book,op],u,booked,
    PlacementIndividualOutputReadback.readback h.fmt h.policy h.size h.valid h.charge out⟩

theorem decision :
    (∃ t, run m r p ix k x i ma old msg prior total done s = .ok () t) ↔
      Admitted ma rec raw (word ma 91-prior) (total-prior) (opening old) done := by
  constructor
  · rintro ⟨t,ok⟩
    obtain ⟨⟨⟩,v,book,_⟩ := (bind_ok_iff ..).mp ok
    exact (PlacementIndividualBookDecision.admitted h.booking).mp ⟨v,book⟩
  · intro yes
    obtain ⟨t,op,_⟩ := commit h yes
    exact ⟨t,op⟩

theorem receipt (op : run m r p ix k x i ma old msg prior total done s = .ok () t) :
    Posted s t m r p i ma rec old raw msg rt actor prior total done := by
  obtain ⟨v,run,posted⟩ := commit h ((decision h).mp ⟨t,op⟩)
  rw [run] at op
  cases op
  exact posted

theorem refusal (no : ¬ Admitted ma rec raw (word ma 91-prior) (total-prior) (opening old) done) :
    let op := run m r p ix k x i ma old msg prior total done s
    ∃ t, op = .err (PlacementIndividualBookRefusal.reason raw (word ma 91-prior) (total-prior)
      (opening old) done) t ∧ OwnerReceipt.visible s op = s ∧ traceOf t = traceOf s := by
  obtain ⟨v,err,_,quiet⟩ := PlacementIndividualBookRefusal.rejection h.booking no total
  dsimp only
  rw [run,CollectSequence.refused err]
  exact ⟨v,rfl,rfl,quiet⟩

end Program.PlacementIndividualBookSequence
