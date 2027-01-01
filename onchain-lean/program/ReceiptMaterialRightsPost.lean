import ReceiptMaterialRightsMath

namespace Program.ReceiptMaterialRightsPost
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open ReceiptMaterialRule
open ReceiptMaterialData (Width)
open ReceiptFinalHistorical
open WideDivide (pack)
open FlatDefaultRead (block)
variable {b z : Bundle}

structure Post (b : Bundle) : Prop where
  size : (progressImage b).length = b.g.raw.data.length
  count : Wire.read (progressImage b) 42 4 = remaining b.g - 1
  net : Wire.read (progressImage b) 46 16 = pack (after b)
  pos : Wire.read (progressImage b) 62 16 = paid b.g + credit b
  neg : Wire.read (progressImage b) 78 16 = debt b.g + cancelled b
  flag : Wire.read (progressImage b) 94 1 = Wire.read b.g.raw.data 94 1
  sequence : Wire.read (progressImage b) 95 8 = atoms b.g 95 + 1

theorem post (w : Width b) (ok : allowed b) (room : released b) : Post b := by
  have sz := w.g
  obtain ⟨_,_,_,_,_,_,_,_,last⟩ := room
  obtain ⟨_,limit,bound,_⟩ := ok.2.2
  have count : remaining b.g - 1 < 256^4 :=
    Nat.lt_of_le_of_lt (Nat.sub_le ..) (OwnerDelegate.readBound _ _ _)
  have net : pack (after b) < 256^16 := by
    have h := Int.emod_lt_of_pos (after b) (show (0:Int) < 2^128 by decide)
    unfold pack
    omega
  have pos : paid b.g + credit b < 256^16 :=
    Nat.lt_of_le_of_lt limit (OwnerDelegate.readBound _ _ _)
  have neg : debt b.g + cancelled b < 256^16 :=
    Nat.lt_of_le_of_lt bound (OwnerDelegate.readBound _ _ _)
  have a := block b.g.raw.data 42 4 _ (by omega) count
  have c := a.next 46 16 _ (by omega) net
  have d := c.next 62 16 _ (by rw [a.length];omega) pos
  have e := d.next 78 16 _ (by rw [c.length,a.length];omega) neg
  have f := e.next 95 8 _ (by rw [d.length,c.length,a.length];omega) last
  have len : (progressImage b).length = b.g.raw.data.length :=
    f.length.trans (e.length.trans (d.length.trans (c.length.trans a.length)))
  exact ⟨len,
    (f.before 42 4).trans ((e.before 42 4).trans ((d.before 42 4).trans ((c.before 42 4).trans a.here))),
    (f.before 46 16).trans ((e.before 46 16).trans ((d.before 46 16).trans c.here)),
    (f.before 62 16).trans ((e.before 62 16).trans d.here),
    (f.before 78 16).trans e.here,
    (f.before 94 1).trans ((e.after 94 1).trans
      ((d.after 94 1).trans ((c.after 94 1).trans (a.after 94 1)))),
    f.here⟩

theorem interpret (p : Post b) (ok : allowed b) :
    net (result b).g = after b := by
  change RiskWire.signed (progressImage b) 46 16 = _
  have eq := FundSigned.representable (after b) (ReceiptMaterialRightsMath.safe ok)
  rw [RiskWire.signed,p.net]
  unfold FundSigned.signed at eq
  split at eq <;> split <;> omega

structure Next (b z : Bundle) : Prop where
  fixed : z.r = b.r
  count : remaining z.g + 1 = remaining b.g
  signed : net z.g = net b.g - value b
  funded : paid z.g = paid b.g + credit b
  loss : debt z.g = debt b.g + cancelled b
  finalFlag : byte z.g.raw 94 = byte b.g.raw 94
  next : atoms z.g 95 = atoms b.g 95 + 1
  valid : active z.r z.g
  closed : remaining z.g = 0 → net z.g = 0 ∧ ¬ progressOK z

theorem preserved (w : Width b) (ok : allowed b) (room : released b) :
    Next b (result b) := by
  have p := post w ok room
  have count : remaining (result b).g = remaining b.g - 1 := p.count
  have pos : paid (result b).g = paid b.g + credit b := p.pos
  have neg : debt (result b).g = debt b.g + cancelled b := p.neg
  have sig := interpret p ok
  obtain ⟨nz,remains,claim,loss,last,eq⟩ := ReceiptMaterialRightsMath.progress ok
  refine ⟨rfl,by omega,sig,pos,neg,congrArg UInt8.ofNat p.flag,p.sequence,⟨ok.1.1,?_⟩,?_⟩
  · change resumed b.r (result b).g
    rw [resumed,count,pos,neg,sig]
    exact ⟨claim,loss,by omega,.inl (by omega),by omega,eq⟩
  · intro endCount
    exact ⟨sig.trans (last (count.symm.trans endCount)),fun h => h.1 endCount⟩

end Program.ReceiptMaterialRightsPost
