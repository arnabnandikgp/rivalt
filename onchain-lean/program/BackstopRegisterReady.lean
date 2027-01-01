import BackstopRegisterSpace

namespace Program.BackstopRegisterReady
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopRegisterRule
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {f : Fixed} {k : Bumps}
open BackstopRegisterWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open BackstopRegisterSpace (Layout)
open BackstopRegisterAuthority (Parents)
open BackstopRegisterFunds (Paid)
open MarketReservesFrame (Window Record)
open MarketReservesRule (price)
open BankSetupMap (Call Outside)
open Governance (asBytes)
open Creation (zeros)
open CreateBank (funds)
open GovernInput (Frame)
open JournalOpenSpace (Parent)
open BackstopRegisterHeader (Images)

abbrev Assets (s : SvmState) (d : Ptr) (rt : Runtime) (r : Row) (n : Nat) (bytes : Bytes) :=
  Record s d rt.env.program n (r.funds.toNat + price rt r n) bytes

structure Ready (s : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (f : Fixed) : Prop where
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  parents : Parents s q f
  owner : funds s q.o = f.o.funds.toNat-total rt f
  root : Assets s q.root rt f.root 1698 (zeros 1698)
  pos : Assets s q.pos rt f.pos 157 (zeros 157)
  cap : Assets s q.cap rt f.cap 127 (zeros 127)
  rk : BytesAt s (keyPtr q.root) (asBytes f.root.raw.account.key)
  pk : BytesAt s (keyPtr q.pos) (asBytes f.pos.raw.account.key)
  ck : BytesAt s (keyPtr q.cap) (asBytes f.cap.raw.account.key)
  ix : BytesAt s q.ix msg

structure Static (s t : SvmState) (q : Slots) : Prop where
  stack : t.stackSp.toNat ≤ s.stackSp.toNat
  frame : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → Outside q.o q.root 1698 j →
    Outside q.o q.pos 157 j → Outside q.o q.cap 127 j → t.mem j = s.mem j
  logs : t.logs = s.logs

theorem staticMemory (paid : Paid s u v t q rt f) : Static s t q := by
  have a := paid.root.2
  have b := paid.pos.2
  have c := paid.cap.2
  refine ⟨Nat.le_trans c.stack (Nat.le_trans b.stack a.stack),?_,c.logs.trans (b.logs.trans a.logs)⟩
  intro j above r p k
  exact (c.keep j (Nat.le_trans b.stack (Nat.le_trans a.stack above)) k).trans
    ((b.keep j (Nat.le_trans a.stack above) p).trans (a.keep j above r))

theorem parent {a : Ptr} {r : Row} {lo hi : Nat} (im : MakerHeader.Image s a r.raw)
    (fr : Window s t lo hi) (stack : t.stackSp.toNat ≤ s.stackSp.toNat)
    (left : lo ≤ (keyPtr a).toNat) (mid : (keyPtr a).toNat+32 ≤ (dataPtr a).toNat)
    (right : (dataPtr a).toNat+r.raw.data.length ≤ hi) : Parent t a r :=
  ⟨⟨Nat.le_trans stack im.info.address.above,
    fr.bytesAt im.info.address.bytes left (by rw [width];omega)⟩,
    fr.bytesAt im.bytes (by omega) right,Nat.le_trans stack im.above⟩

variable (layout : Layout q f)

theorem installed (paid : Paid s u v t q rt f) (layout : Layout q f) :
    Assets t q.root rt f.root 1698 (zeros 1698) ∧
    Assets t q.pos rt f.pos 157 (zeros 157) ∧
    Assets t q.cap rt f.cap 127 (zeros 127) := by
  have a : Assets u q.root rt f.root 1698 (zeros 1698) := by
    unfold Assets
    rw [Nat.add_comm]
    exact Record.allocated paid.root.1
  have b : Assets v q.pos rt f.pos 157 (zeros 157) := by
    unfold Assets
    rw [Nat.add_comm]
    exact Record.allocated paid.pos.1
  have c : Assets t q.cap rt f.cap 127 (zeros 127) := by
    unfold Assets
    rw [Nat.add_comm]
    exact Record.allocated paid.cap.1
  have u0 := paid.root.1.owner.above
  have v0 := paid.pos.1.owner.above
  change u.stackSp.toNat ≤ (ownerPtr q.root).toNat at u0
  change v.stackSp.toNat ≤ (ownerPtr q.pos).toNat at v0
  have v1 := paid.pos.2.stack
  have rz := layout.root
  have pz := layout.pos
  obtain ⟨l0,l1,l2,l3,l4,l5,l6,l7,l8,l9,l10,l11,l12,l13,
    ⟨_,rk,ro,rf,rs,rd,_⟩,⟨_,pk,po,pf,ps,pd,_⟩,⟨_,ck,co,cf,cs,cd,_⟩,rp,pc,ci⟩ := layout
  have left : Window u v (q.root.toNat+40) q.pos.toNat :=
    Window.call (d:=q.pos) paid.pos.2 (by omega) (by omega) (by omega)
  have right : Window v t (q.root.toNat+40) q.cap.toNat :=
    Window.call (d:=q.cap) paid.cap.2 (by omega) (by omega) (by omega)
  have top := Nat.le_of_lt q.cap.toNat_lt
  have paidRoot := a.shift rz left (by omega) (by omega) (Nat.le_of_lt q.pos.toNat_lt)
  exact ⟨paidRoot.shift rz right (by omega) (by omega) top,
    b.shift pz right (by omega) (by omega) top,c⟩

include layout

theorem ready (images : Images s q rt f) (ix : BytesAt s q.ix msg)
    (paid : Paid s u v t q rt f) : Ready t q rt msg f := by
  obtain ⟨a,b,c⟩ := installed paid layout
  have st := staticMemory paid
  have rsz : (1698:Ptr).toNat = 1698 := rfl
  have psz : (157:Ptr).toNat = 157 := rfl
  have csz : (127:Ptr).toNat = 127 := rfl
  have top := st.stack
  have low := images.low
  obtain ⟨l0,l1,l2,l3,l4,l5,l6,l7,l8,l9,l10,l11,l12,l13,
    ⟨_,rk,ro,rf,rs,rd,_⟩,⟨_,pk,po,pf,ps,pd,_⟩,⟨_,ck,co,cf,cs,cd,_⟩,rp,pc,ci⟩ := layout
  have mid : Window s t ((q.o+ABI.accLamportsOffset).toNat+8) q.root.toNat := by
    intro j ge lt
    apply st.frame j (by omega) <;>
      unfold Outside inSpanNat <;> omega
  have before : Window s t ACC_MEM_LO.toNat (q.o+ABI.accLamportsOffset).toNat := by
    intro j ge lt
    apply st.frame j (by omega) <;>
      unfold Outside inSpanNat <;> omega
  have g := images.g.info.address
  have par : Parents t q f :=
    ⟨⟨Nat.le_trans top g.above,before.bytesAt g.bytes l0 (by rw [width];omega)⟩,
      paid.cap.1.signer,
      parent images.cfg mid top l3 l4 (by omega),
      parent images.dom mid top (by omega) l6 (by omega),
      parent images.m mid top (by omega) l8 (by omega),
      parent images.b mid top (by omega) l10 (by omega),
      parent images.src mid top (by omega) l12 l13⟩
  refine ⟨Nat.le_trans top low,par,paid.debit,a,b,c,?_,?_,?_,?_⟩
  · apply BankFundMeta.keep images.root.info.address.bytes
    intro j ge lt
    rw [width] at lt
    apply st.frame j (by omega) <;> unfold Outside inSpanNat <;> omega
  · apply BankFundMeta.keep images.pos.info.address.bytes
    intro j ge lt
    rw [width] at lt
    apply st.frame j (by omega) <;> unfold Outside inSpanNat <;> omega
  · apply BankFundMeta.keep images.cap.info.address.bytes
    intro j ge lt
    rw [width] at lt
    apply st.frame j (by omega) <;> unfold Outside inSpanNat <;> omega
  · apply BankFundMeta.keep ix
    intro j ge lt
    apply st.frame j (by omega) <;> unfold Outside inSpanNat <;> omega

theorem Ready.later {n : Nat} (ready : Ready s q rt msg f) (fr : Frame s t n) :
    Ready t q rt msg f := by
  have rz := layout.root
  have pz := layout.pos
  have cz := layout.cap
  have low := ready.low
  have high := fr.level
  have w := Window.stack (hi:=2^64) fr low
  obtain ⟨l0,l1,l2,l3,l4,l5,l6,l7,l8,l9,l10,l11,l12,l13,
    ⟨_,rk,ro,rf,rs,rd,_⟩,⟨_,pk,po,pf,ps,pd,_⟩,⟨_,ck,co,cf,cs,cd,_⟩,rp,pc,ci⟩ := layout
  exact ⟨by omega,ready.parents.later fr,
    (congrArg UInt64.toNat (w.word (p:=q.o+ABI.accLamportsOffset)
      (by omega) (by have := q.ix.toNat_lt;omega) (by omega))).trans ready.owner,
    ready.root.shift rz w (by omega) (by have := q.ix.toNat_lt;omega) (by omega),
    ready.pos.shift pz w (by omega) (by have := q.ix.toNat_lt;omega) (by omega),
    ready.cap.shift cz w (by omega) (by have := q.ix.toNat_lt;omega) (by omega),
    w.bytesAt ready.rk (by omega) ready.rk.fits,w.bytesAt ready.pk (by omega) ready.pk.fits,
    w.bytesAt ready.ck (by omega) ready.ck.fits,w.bytesAt ready.ix (by omega) ready.ix.fits⟩

end Program.BackstopRegisterReady
