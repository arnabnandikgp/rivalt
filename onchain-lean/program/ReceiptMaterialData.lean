import ReceiptMaterialInput
import ReceiptFinalData

namespace Program.ReceiptMaterialData
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptMaterialRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptMaterialWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open JournalOpenSpace (Parent)
open GovernInput (Frame)
open ReceiptMaterialInput (Images)

structure Data (s : SvmState) (q : Slots) (msg : Bytes) (b : Bundle) : Prop where
  above : s.stackSp.toNat ≤ q.ix.toNat
  ix : BytesAt s q.ix msg
  count : q.count = UInt64.ofNat b.size
  d : Parent s q.d b.d
  m : Parent s q.m b.m
  ma : Parent s q.ma b.ma
  ip : Parent s q.ip b.ip
  ex : Parent s q.ex b.ex
  l : Parent s q.l b.l
  r : Parent s q.r b.r
  g : Parent s q.g b.g
  res : b.extra = true → Parent s q.res b.res

structure Width (b : Bundle) : Prop where
  d : 82 ≤ b.d.raw.data.length
  m : 83 ≤ b.m.raw.data.length
  ma : 162 ≤ b.ma.raw.data.length
  ip : 157 ≤ b.ip.raw.data.length
  ex : 124 ≤ b.ex.raw.data.length
  l : 76 ≤ b.l.raw.data.length
  r : 370 ≤ b.r.raw.data.length
  g : 103 ≤ b.g.raw.data.length

theorem width (hh : header rt b) : Width b := by
  obtain ⟨⟨d,m,ma,_,_,ip,_,ex,_,l,_⟩,r,g,_⟩ := hh
  exact ⟨d.2.2.1,m.2.2.1,ma.2.2.1,ip.2.2.1,ex.2.2.1,l.2.2.1,r.2.2.1,g.2.2.1⟩

theorem Data.cash (h : Data s q msg b) : ReceiptFinalData.Data s q.cash msg b.cash :=
  ⟨h.above,h.ix,h.d,h.m,h.r,h.r,h.r,h.r,h.l,h.r,h.r,h.r,h.r,h.r,h.r,h.g⟩

theorem Data.adl (h : Data s q msg b) : AdlPermitFields.Data s q.adl b.adl :=
  ⟨h.r.key,h.d,h.m,h.r,h.r,h.r,h.r,h.ma,h.ip,h.r,h.ex⟩

theorem Width.cash (w : Width b) : ReceiptFinalData.Width b.cash := by
  refine ⟨w.d,w.m,?_,?_,?_,w.l,?_,?_,?_,w.r,w.g⟩ <;>
    change _ ≤ b.r.raw.data.length <;> have := w.r <;> omega

theorem Width.adl (w : Width b) : AdlPermitFields.Width b.adl := by
  refine ⟨w.d,w.m,?_,?_,?_,?_,w.ma,w.ip,?_,w.ex⟩ <;>
    change _ ≤ b.r.raw.data.length <;> have := w.r <;> omega

theorem Data.later {k : Nat} (im : Data s q msg b) (fr : Frame s t k) : Data t q msg b :=
  ⟨Nat.le_trans (by have := fr.level;omega) im.above,
    OwnerScratch.keepInput im.ix im.above (GovernInput.below fr),im.count,
    im.d.later fr,
    im.m.later fr,
    im.ma.later fr,
    im.ip.later fr,
    im.ex.later fr,
    im.l.later fr,
    im.r.later fr,
    im.g.later fr,
    fun yes => (im.res yes).later fr⟩

theorem inputs (im : Images s q rt b) (above : s.stackSp.toNat ≤ q.ix.toNat)
    (message : BytesAt s q.ix msg) : Data s q msg b :=
  ⟨above,message,im.count,
    ⟨im.d.info.address,im.d.data,Nat.le_trans im.low im.d.high⟩,
    ⟨im.m.info.address,im.m.data,Nat.le_trans im.low im.m.high⟩,
    ⟨im.ma.info.address,im.ma.data,Nat.le_trans im.low im.ma.high⟩,
    ⟨im.ip.info.address,im.ip.data,Nat.le_trans im.low im.ip.high⟩,
    ⟨im.ex.info.address,im.ex.data,Nat.le_trans im.low im.ex.high⟩,
    ⟨im.l.info.address,im.l.data,Nat.le_trans im.low im.l.high⟩,
    ⟨im.r.info.address,im.r.data,Nat.le_trans im.low im.r.high⟩,
    ⟨im.g.info.address,im.g.data,Nat.le_trans im.low im.g.high⟩,
    fun yes => ⟨(im.res yes).info.address,(im.res yes).data,Nat.le_trans im.low (im.res yes).high⟩⟩

end Program.ReceiptMaterialData
