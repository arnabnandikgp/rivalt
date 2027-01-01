import ReceiptMaterialRightsLedger

namespace Program.ReceiptMaterialRightsCash
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open ReceiptMaterialRule
open ReceiptMaterialData (Width)
open ReceiptFinalHistorical
open FlatDefaultRead (block)
variable {rt : StartRule.Runtime} {b z : Bundle}

structure Position (b z : Bundle) : Prop where
  balance : atoms z.ip 45 = positionCredit b
  qty : atoms z.ip 57 = 0
  basis : amount z.ip 65 = 0
  checkpoint : amount z.ip 81 = 0
  trading : amount z.ip 97 = 0
  funding : amount z.ip 113 = 0
  next : atoms z.ip 129 = atoms b.ip 129 + 1
  fraction : atoms z.ip 149 = positionDust b

theorem position (w : Width b) (room : released b) : Position b (result b) := by
  have sz := w.ip
  obtain ⟨_,limit,enough,_,step,_⟩ := room
  unfold allocated cap at limit
  have cash : positionCredit b < 256^8 := by unfold positionCredit;split <;> omega
  have dust : positionDust b < 256^8 := by
    have h := (ReceiptMaterialRightsMath.payout b).2
    unfold scale at h
    unfold positionDust
    split <;> omega
  have a := block b.ip.raw.data 45 8 _ (by omega) cash
  have c := a.next 57 8 0 (by omega) (by decide)
  have d := c.next 65 16 0 (by rw [a.length];omega) (by decide)
  have e := d.next 81 16 0 (by rw [c.length,a.length];omega) (by decide)
  have f := e.next 97 16 0 (by rw [d.length,c.length,a.length];omega) (by decide)
  have g := f.next 113 16 0 (by rw [e.length,d.length,c.length,a.length];omega) (by decide)
  have i := g.next 129 8 _ (by rw [f.length,e.length,d.length,c.length,a.length];omega) step
  have j := i.next 149 8 _ (by rw [g.length,f.length,e.length,d.length,c.length,a.length];omega) dust
  exact ⟨(j.before 45 8).trans ((i.before 45 8).trans ((g.before 45 8).trans ((f.before 45 8).trans ((e.before 45 8).trans ((d.before 45 8).trans ((c.before 45 8).trans (a.here))))))),
    (j.before 57 8).trans ((i.before 57 8).trans ((g.before 57 8).trans ((f.before 57 8).trans ((e.before 57 8).trans ((d.before 57 8).trans (c.here)))))),
    (j.before 65 16).trans ((i.before 65 16).trans ((g.before 65 16).trans ((f.before 65 16).trans ((e.before 65 16).trans (d.here))))),
    (j.before 81 16).trans ((i.before 81 16).trans ((g.before 81 16).trans ((f.before 81 16).trans (e.here)))),
    (j.before 97 16).trans ((i.before 97 16).trans ((g.before 97 16).trans (f.here))),
    (j.before 113 16).trans ((i.before 113 16).trans (g.here)),
    (j.before 129 8).trans (i.here),
    j.here⟩

theorem choice (tailOK : tail rt b) :
    (b.extra = true ↔ trader b) ∧
    (b.extra = true → b.res.raw.data.length = 100 ∧ atoms b.ip 149 = 0) := by
  unfold tail at tailOK
  split at tailOK
  · rename_i isTrader
    obtain ⟨zero,yes,_,valid⟩ := tailOK
    exact ⟨⟨fun _ => isTrader,fun _ => yes⟩,fun _ => ⟨valid.2.1.2.1,zero⟩⟩
  · rename_i other
    simp [tailOK,other]

theorem residual (tailOK : tail rt b) (ret : retained b) :
    prior (result b) = (if b.extra then dust b else 0) ∧
    (b.extra = true → atoms (result b).res 92 = atoms b.res 92 + 1) := by
  by_cases yes : b.extra = true
  · have size := ((choice tailOK).2 yes).1
    have small := (ReceiptMaterialRightsMath.payout b).2
    unfold scale at small
    have a := block b.res.raw.data 76 16 (dust b) (by omega) (by omega)
    have c := a.next 92 8 _ (by omega) (ret yes).2
    have extra : (result b).extra = true := yes
    rw [prior,ite_eq_left extra,ite_eq_left yes]
    exact ⟨(c.before 76 16).trans a.here,fun _ => c.here⟩
  · have extra : (result b).extra ≠ true := yes
    simp [prior,extra,yes]

end Program.ReceiptMaterialRightsCash
