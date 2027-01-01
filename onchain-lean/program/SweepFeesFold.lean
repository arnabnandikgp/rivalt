import SweepFeesEligible
import SweepFeesFolded

namespace Program.SweepFeesFold
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open SweepFeesMath (plus minus before able)
open LaneEndSigns (wordNat)
open SweepFeesClassify (Balances widths)
open FundBuffer (Prefix Source headerBytes)
open EventBuffer (descriptor)
open Governance (field asBytes)
open CollectSequence (bind)
open SweepFeesClassify (check classify)
open SweepFeesFolded (Sources emit payload)
open SweepFeesEligible (eligible)
open SweepFeesPending (SlotsAt pending)

structure Ready (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  src : Sources s q b
  ledger : Source s (dataPtr q.l) b.l.raw.data
  ins : Source s (dataPtr q.i) b.i.raw.data
  vault : Source s (dataPtr q.v) b.v.raw.data
  source : Source s (dataPtr q.w) b.w.raw.data
  room : 88 ≤ s.stackSp.toNat

theorem Ready.balances (r : Ready s q b) : Balances s q b :=
  ⟨r.ledger.image,r.src.fees.image,r.ins.image,r.vault.image,r.source.image⟩

theorem Ready.after (r : Ready s q b) {e : Bytes} (ev : GovernEmit.Emits s t e) : Balances t q b := by
  have same {k : Ptr} {x : Bytes} (im : Source s k x) : BytesAt t k x :=
    FundEvent.move im.image (fun j lo _ => ev.keep j (Nat.le_trans im.above lo))
  exact ⟨same r.ledger,same r.src.fees,same r.ins,same r.vault,same r.source⟩

def fold (q : Slots) (n : Ptr) := SweepFees.fold q.d q.m (dataPtr q.l)
    (dataPtr q.f) (dataPtr q.i) (dataPtr q.v) (dataPtr q.w) n
def start (q : Slots) : SolanaM Ptr := pending q >>= fold q

theorem parts (q : Slots) (n : Ptr) :
    fold q n = (do check q n; emit q n; eligible q n) := by
  by_cases z : n = 0 <;>
    simp [fold,SweepFees.fold,SweepFeesClassify.check,emit,eligible,z]

theorem checked {x : Ptr} (head : header rt b) (r : Ready s q b) (eq : n.toNat = atoms b) :
    fold q n s = .ok x t ↔ accounting b ∧ x = amount b ∧ emit q n s = .ok () t := by
  obtain ⟨u,run,ev⟩ := SweepFeesFolded.logged head r.src n r.room
  have step := SweepFeesEligible.step (x:=x) (t:=t) head (r.after ev) eq
  rw [parts,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨w,op,last⟩
    obtain ⟨ok,rfl⟩ := (classify head r.balances eq).mp op
    rw [bind run] at last
    obtain ⟨can,hx,rfl⟩ := (step ok).mp last
    exact ⟨SweepFeesMath.stages.mpr ⟨ok,can⟩,hx,run⟩
  · rintro ⟨ok,hx,same⟩
    rw [run] at same
    cases same
    obtain ⟨first,last⟩ := SweepFeesMath.stages.mp ok
    exact ⟨_,(classify head r.balances eq).mpr ⟨first,rfl⟩,
      (bind_ok_iff ..).mpr ⟨(),_,run,(step first).mpr ⟨last,hx,rfl⟩⟩⟩

def qty (b : Bundle) := UInt64.ofNat (atoms b)
theorem quantity (ok : accounting b) : (qty b).toNat = atoms b :=
  by rw [qty,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (SweepFeesMath.fit ok).2.2.2]

structure Folded (s t : SvmState) (b : Bundle) : Prop extends GovernEmit.Emits s t (folded b) where
  level : t.stackSp.toNat+88 = s.stackSp.toNat

theorem accepted {x : Ptr} (head : header rt b) (keys : SweepFeesRule.set rt b) (r : Ready s q b)
    (im : SlotsAt s q b) :
    start q s = .ok x t ↔ accounting b ∧ x = amount b ∧ emit q (qty b) s = .ok () t := by
  rw [start,bind_ok_iff]
  constructor
  · rintro ⟨a,u,m,post⟩
    obtain ⟨eq,rfl⟩ := (SweepFeesPending.counted im keys).mp m
    obtain ⟨ok,hx,log⟩ := (checked head r eq).mp post
    exact ⟨ok,hx,by rw [←UInt64.toNat_inj.mp (eq.trans (quantity ok).symm)];exact log⟩
  · rintro ⟨ok,hx,log⟩
    exact ⟨_,_,(SweepFeesPending.counted im keys).mpr ⟨quantity ok,rfl⟩,
      (checked head r (quantity ok)).mpr ⟨ok,hx,log⟩⟩

theorem emitted (head : header rt b) (r : Ready s q b) (ok : accounting b)
    (log : emit q (qty b) s = .ok () t) : Folded s t b := by
  obtain ⟨u,run,ev⟩ := SweepFeesFolded.logged head r.src (qty b) r.room
  rw [SweepFeesFolded.exactEvent (quantity ok) ok] at ev
  rw [run] at log
  cases log
  refine ⟨ev,?_⟩
  rw [SweepFeesFolded.level run,minus (x:=s.stackSp) (y:=88) r.room,show (88:Ptr).toNat = 88 by rfl]
  have := r.room
  omega

end Program.SweepFeesFold
