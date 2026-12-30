import LaneCashLeg

namespace Program.LaneCashPast
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts money)
open LaneCashProvisional (Shape)
open LaneCashPayRun (Refusal)
open LaneCashHealth (funded)
open CollectSequence (bind refused)
open TickMemberFunds (allowed test)
open LaneCashLeg (inspect spent)
open GovernInput (Frame)
variable {s t : SvmState} {ctx ip r layout c f : Ptr} {a : Accounts}

def start (ip : Ptr) : SolanaM Unit := do
  inspect ip
  let cash ← loadU64 ip 45
  let frac ← loadU64 ip 149
  SolanaM.require (test cash frac) 6013

def sound (a : Accounts) :=
  Portfolio.validLeg (Venue.Release.leg a.position) ∧ funded (money a).cash (money a).fraction

theorem funds (im : BytesAt s ip a.position.data) (shape : Shape a) :
    test (s.readU64 (ip+45)) (s.readU64 (ip+149)) ↔ funded (money a).cash (money a).fraction := by
  have sz := shape.position
  have c : (s.readU64 (ip+45)).toNat = (money a).cash := read64 im 45 (by omega)
  have f : (s.readU64 (ip+149)).toNat = (money a).fraction := read64 im 149 (by omega)
  rw [TickMemberFunds.exact,allowed,TickMemberFunds.funds,c,f]
  simp only [funded,Bool.and_eq_true,decide_eq_true_eq]
  rfl

theorem check (im : BytesAt s ip a.position.data) (shape : Shape a)
    (room : 48 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ ip.toNat) :
    (sound a ∧ ∃ t, start ip s = .ok () t ∧ Frame s t (spent s ip)) ∨
    (¬sound a ∧ Refusal s (start ip)) := by
  rcases LaneCashLeg.classify im shape room above with ⟨valid,t,op,fr⟩|⟨no,code,t,bad,trace⟩
  · have moved : BytesAt t ip a.position.data :=
      FundEvent.move im (fun j _ _ => fr.keep j (by omega))
    have eq : start ip s = SolanaM.require (test (t.readU64 (ip+45)) (t.readU64 (ip+149))) 6013 t := by
      rw [start,bind op];rfl
    cases yes : test (t.readU64 (ip+45)) (t.readU64 (ip+149))
    · exact Or.inr ⟨fun h => Bool.false_ne_true (yes.symm.trans ((funds moved shape).mpr h.2)),
        6013,t,by rw [eq,yes];rfl,fr.trace⟩
    · exact Or.inl ⟨⟨valid,(funds moved shape).mp yes⟩,t,by rw [eq,yes];rfl,fr⟩
  · exact Or.inr ⟨fun h => no h.1,code,t,refused bad _,trace⟩

def remove (ctx : Ptr) : SolanaM Unit := do
  let old := ctx+240
  if (← loadU8 old 0) == 1 then
    let page ← inputAddr (← loadU64 ctx 416) 4393
    let cell ← Tick.cellAt page old
    let scratch ← stackAlloc 64
    memcpy scratch cell 60
    let count ← loadU32 cell 0
    SolanaM.require (count > 0 && !(← Wide.less (cell+44) (old+59))) 6023
    storeU32 scratch 0 (count-1)
    Wide.sub (scratch+12) (cell+12) (old+27)
    Wide.sub (scratch+28) (cell+28) (old+43)
    Wide.sub (scratch+44) (cell+44) (old+59)
    Tick.consistent scratch old
    let _ ← Tick.envelope scratch
    return ()

theorem stages (ctx ip r layout : Ptr) :
    LaneCashRisk.previous ctx ip r layout = (do
      start ip
      Tick.before ctx r ip layout
      remove ctx : SolanaM Unit) := by
  simp only [LaneCashRisk.previous,start,inspect,remove,CollectLeg.size,CollectLeg.short,test,
    GovernRole.assoc,decide_eq_true_eq]

end Program.LaneCashPast
