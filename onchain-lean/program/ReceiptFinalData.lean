import ReceiptFinalInput
import FlatDefaultData
namespace Program.ReceiptFinalData
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open JournalOpenSpace (Parent)
open GovernInput (Frame)
open ReceiptFinalInput (Images)

structure Data (s : SvmState) (q : Slots) (msg : Bytes) (b : Bundle) : Prop where
  above : s.stackSp.toNat ≤ q.ix.toNat
  ix : BytesAt s q.ix msg
  d : Parent s q.d b.d
  m : Parent s q.m b.m
  i : Parent s q.i b.i
  mint : Parent s q.mint b.mint
  a : Parent s q.a b.a
  v : Parent s q.v b.v
  l : Parent s q.l b.l
  x : Parent s q.x b.x
  w : Parent s q.w b.w
  pool : Parent s q.pool b.pool
  j : Parent s q.j b.j
  tok : Parent s q.tok b.tok
  r : Parent s q.r b.r
  g : Parent s q.g b.g

structure Width (b : Bundle) : Prop where
  d : 82 ≤ b.d.raw.data.length
  m : 83 ≤ b.m.raw.data.length
  i : 92 ≤ b.i.raw.data.length
  mint : 82 ≤ b.mint.raw.data.length
  v : 165 ≤ b.v.raw.data.length
  l : 76 ≤ b.l.raw.data.length
  w : 165 ≤ b.w.raw.data.length
  pool : 88 ≤ b.pool.raw.data.length
  j : 204 ≤ b.j.raw.data.length
  r : 370 ≤ b.r.raw.data.length
  g : 103 ≤ b.g.raw.data.length

theorem width (hh : header rt b) : Width b := by
  obtain ⟨⟨d,m,i,_⟩,⟨_,_,_,mint,v,w⟩,⟨l,_,pool,_,j,_⟩,⟨r,g,_⟩⟩ := hh
  exact ⟨d.2.2.1,m.2.2.1,i.2.2.1,Nat.le_of_eq mint.symm,Nat.le_of_eq v.2.2.1.symm,
    l.2.2.1,Nat.le_of_eq w.2.2.1.symm,pool.2.2.1,j.2.2.1,r.2.2.1,g.2.2.1⟩

theorem Data.cash (h : Data s q msg b) : FlatDefaultData.Data s q.cash msg b.cash :=
  ⟨h.above,h.ix,h.d,h.m,h.r,h.r,h.r,h.r,h.r,h.r,h.i,h.mint,h.a,h.v,h.l,h.x,h.w,
    h.pool,h.j,h.g,h.tok⟩

theorem Data.later {k : Nat} (im : Data s q msg b) (fr : Frame s t k) : Data t q msg b :=
  ⟨Nat.le_trans (by have := fr.level;omega) im.above,
    OwnerScratch.keepInput im.ix im.above (GovernInput.below fr),
    im.d.later fr,
    im.m.later fr,
    im.i.later fr,
    im.mint.later fr,
    im.a.later fr,
    im.v.later fr,
    im.l.later fr,
    im.x.later fr,
    im.w.later fr,
    im.pool.later fr,
    im.j.later fr,
    im.tok.later fr,
    im.r.later fr,
    im.g.later fr⟩

theorem inputs (im : Images s q rt b) (above : s.stackSp.toNat ≤ q.ix.toNat)
    (message : BytesAt s q.ix msg) : Data s q msg b :=
  ⟨above,message,
    ⟨im.d.info.address,im.d.data,Nat.le_trans im.low im.d.high⟩,
    ⟨im.m.info.address,im.m.data,Nat.le_trans im.low im.m.high⟩,
    ⟨im.i.info.address,im.i.data,Nat.le_trans im.low im.i.high⟩,
    ⟨im.mint.info.address,im.mint.data,Nat.le_trans im.low im.mint.high⟩,
    ⟨im.a.info.address,im.a.data,Nat.le_trans im.low im.a.high⟩,
    ⟨im.v.info.address,im.v.data,Nat.le_trans im.low im.v.high⟩,
    ⟨im.l.info.address,im.l.data,Nat.le_trans im.low im.l.high⟩,
    ⟨im.x.info.address,im.x.data,Nat.le_trans im.low im.x.high⟩,
    ⟨im.w.info.address,im.w.data,Nat.le_trans im.low im.w.high⟩,
    ⟨im.pool.info.address,im.pool.data,Nat.le_trans im.low im.pool.high⟩,
    ⟨im.j.info.address,im.j.data,Nat.le_trans im.low im.j.high⟩,
    ⟨im.tok.info.address,im.tok.data,Nat.le_trans im.low im.tok.high⟩,
    ⟨im.r.info.address,im.r.data,Nat.le_trans im.low im.r.high⟩,
    ⟨im.g.info.address,im.g.data,Nat.le_trans im.low im.g.high⟩⟩

end Program.ReceiptFinalData
