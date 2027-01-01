import LaneCashMemberStop

namespace Program.LaneCashDestination
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts policy)
open LaneCashPlan (Plan destination)
open LaneCashPayRun (Refusal)
open CollectSequence (bind refused)
open LaneCashPrior (orders)
open TickMemberImage (Image LocationOK)
open LaneCashMemberData (held destinationHere)
open TickMemberTag (tag)
open LaneCashMemberStart (Start)
open TickAfter (page make)
variable {s t : SvmState} {ctx ip r layout : Ptr} {a : Accounts} {plan : Plan} {w : Ptr}

def licensed (a : Accounts) := (policy a).reservedCash == 0 || orders a

def location (a : Accounts) (plan : Plan) :=
  Venue.Tick.atTick (destination plan) (LaneCashPrior.width a)

def fits (a : Accounts) (plan : Plan) :=
  orders a = true ∨ plan.position.q = 0 ∨ TickLocate.valid (location a plan)

theorem equivalent (h : Start s ctx ip w a plan) :
    LocationOK plan.position (s.readU64 (ip+45)) (s.readU64 (ip+149)) w (orders a) ↔ fits a plan := by
  rw [LocationOK,destinationHere h.words,h.width]
  rfl

theorem route (h : Start s ctx ip w a plan) (wd : s.readU64 (layout+46) = w) (r : Ptr) :
    Tick.after ctx r ip layout (s.readU64 (ip+45)) s = (do
      SolanaM.require (licensed a) 6012
      make ctx ip (s.readU64 (ip+45)) w
      page ctx r ((← loadU8 (ctx+328) 0) == 1) : SolanaM Unit) s := by
  rw [Tick.after,bind (show loadU64 ip 137 s = .ok (s.readU64 (ip+137)) s by rfl),
    bind (show loadU32 ip 145 s = .ok (s.readU32 (ip+145)) s by rfl)]
  have eq : (s.readU64 (ip+137) == 0 || s.readU32 (ip+145) != 0) = licensed a := held h.words
  rw [eq]
  cases licensed a
  · have no : SolanaM.require false 6012 s = .err 6012 s := rfl
    rw [refused no,refused no]
  · have pass : SolanaM.require true 6012 s = .ok () s := rfl
    rw [bind pass,bind pass,bind (show loadU64 layout 46 s = .ok w s by rw [← wd];rfl)]
    rfl

def Built (s t : SvmState) (ctx ip w : Ptr) (a : Accounts) (plan : Plan) :=
  Image s t (ctx+328) (s.readU64 (ip+45)) (s.readU64 (ip+149)) w plan.position (orders a)

theorem produced (h : Start s ctx ip w a plan) (wd : s.readU64 (layout+46) = w) (r : Ptr) :
    let op := Tick.after ctx r ip layout (s.readU64 (ip+45))
    (licensed a = true ∧ fits a plan ∧ ∃ t, make ctx ip (s.readU64 (ip+45)) w s = .ok () t ∧ Built s t ctx ip w a plan ∧
      op s = page ctx r (tag plan.position (orders a) == 1) t) ∨
    (¬(licensed a = true ∧ fits a plan) ∧ Refusal s op) := by
  dsimp only
  cases go : licensed a
  · refine Or.inr ⟨by simp,6012,s,?_,rfl⟩
    rw [route h wd,go];rfl
  have pass : SolanaM.require true 6012 s = .ok () s := rfl
  by_cases fit : fits a plan
  · obtain ⟨t,step,im⟩ := (TickMemberImage.decideLocation h.inputs h.funds).1 ((equivalent h).mpr fit)
    have act : make ctx ip (s.readU64 (ip+45)) w s = .ok () t := step
    have tagEq := (TickMemberTag.classification im).1
    refine Or.inl ⟨rfl,fit,t,act,im,?_⟩
    rw [route h wd,go,bind pass,bind act,bind (show loadU8 (ctx+328) 0 t =
        .ok (tag plan.position (orders a)) t by
      rw [← tagEq];simp only [loadU8,rawLoadU8,UInt64.add_zero])]
  · obtain ⟨t,no,quiet⟩ := LaneCashMemberStop.invalid h.inputs h.funds (mt (equivalent h).mp fit)
    have act : make ctx ip (s.readU64 (ip+45)) w s = .err 6021 t := no
    refine Or.inr ⟨fun ok => fit ok.2,6021,t,?_,quiet⟩
    rw [route h wd,go,bind pass,refused act]

theorem decision (h : Start s ctx ip w a plan) (wd : s.readU64 (layout+46) = w) (r : Ptr) :
    let op := Tick.after ctx r ip layout (s.readU64 (ip+45))
    (licensed a = true ∧ fits a plan ∧ ∃ t, Built s t ctx ip w a plan ∧
      op s = page ctx r (tag plan.position (orders a) == 1) t) ∨
    (¬(licensed a = true ∧ fits a plan) ∧ Refusal s op) := by
  rcases produced h wd r with ⟨go,fit,t,_,im,step⟩|no
  · exact Or.inl ⟨go,fit,t,im,step⟩
  · exact Or.inr no

end Program.LaneCashDestination
