import LaneCashMemberStart

namespace Program.LaneCashMemberStop
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open TickMemberFunds (allowed)
open TickMemberWeight (member Words)
open LaneCashMemberWords (qty)
open TickMemberImage (Inputs LocationOK)
open TickMemberLive (live linked)
open TickMemberFrame (Separate)
variable {s t u : SvmState} {ip r : Ptr} {w f c q dst : Ptr} {leg0 : Rivalt.Risk.Leg}
    {pending : Bool}

theorem location (space : TickMemberFunds.Room s dst)
    (sep : Separate s ip r) (words : Words s dst ip r leg0)
    (ok : allowed c f) (qty : TickIndex.lots q = leg0.q) (active : TickMemberLive.Live leg0 w)
    (bad : ¬TickLocate.valid (Venue.Tick.atTick (member leg0 c f) w.toNat)) :
    ∃ t, live dst ip r q c f w s = .err 6021 t ∧ traceOf t = traceOf s := by
  obtain ⟨u,op,fr,data,_⟩ := TickMemberActive.run space sep words ok qty
  have depth := fr.level
  obtain ⟨room,above,cap⟩ := space
  have ready : TickScratch.Space u dst := ⟨by omega,by omega,by omega⟩
  obtain ⟨t,result,_,stop⟩ := TickLocate.decision ready (linked ok active data)
  exact ⟨t,by rw [live,bind op];exact stop bad,result.quiet.trans fr.quiet⟩

theorem invalid (h : Inputs s dst ip r w f leg0 pending) (ok : allowed c f)
    (bad : ¬LocationOK leg0 c f w pending) :
    ∃ t, Tick.memberImage dst ip r c w s = .err 6021 t ∧ traceOf t = traceOf s := by
  simp only [LocationOK,not_or,Bool.not_eq_true] at bad
  obtain ⟨off,nz,reject⟩ := bad
  obtain ⟨sep,words,active⟩ := h.active off nz
  obtain ⟨u,clear,step⟩ := TickMemberImage.clearStep h ok
  have fr := clear.frame
  have depth := fr.level
  obtain ⟨room,above,cap⟩ := h.space
  have ready : TickMemberFunds.Room u dst := ⟨by omega,by omega,cap⟩
  obtain ⟨t,fail,quiet⟩ := location ready (TickMemberFrame.advance fr sep)
    (TickMemberFrame.words fr sep words) ok h.quantity active reject
  refine ⟨t,?_,quiet.trans fr.quiet⟩
  rw [step,TickMemberRoute.branch,h.pending,off]
  simp only [Bool.false_eq_true,ite_false,TickMemberImage.zero,h.quantity,ite_eq_right nz]
  exact fail

end Program.LaneCashMemberStop
