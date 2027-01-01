import BackstopReleaseOriginal

namespace Program.BackstopReleaseHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open Governance (asBytes field)
open LaneEndRule (State settle room)
open LaneEndWitness (Extra)
open BackstopReleaseRule
variable {f : Fixed} {z : Extra} {y : State} {slot : UInt64}
open BackstopReleaseRoute
open StartInput (Input)
open BankTable (descriptor)
open GovernInput (Frame)
variable {q : Slots} {i count used : Nat}

structure Images (s : SvmState) (q : Slots) (rt : Runtime) (f : Fixed) : Prop where
  base : BackstopExitHeader.Images s q.notice rt f.notice
  pos : MakerHeader.Image s q.p f.position.raw
  member : MakerHeader.Image s q.r f.membership.raw
  budget : MakerHeader.Image s q.b f.budget.raw
  maWrite : s.mem (q.m+2) ≠ 0 ↔ f.margin.raw.account.writable = true
  posWrite : s.mem (q.p+2) ≠ 0 ↔ f.position.raw.account.writable = true
  budgetWrite : s.mem (q.b+2) ≠ 0 ↔ f.budget.raw.account.writable = true

def Original (xs : List SerializedAccSpec) := ∀ i, i < 6 → (descriptor xs i).isDup = false

theorem markers (op : check q s = .ok () t) :
    s.mem q.m = ABI.nonDupMarker ∧ s.mem q.c = ABI.nonDupMarker ∧
    s.mem q.p = ABI.nonDupMarker ∧ s.mem q.r = ABI.nonDupMarker ∧
    s.mem q.b = ABI.nonDupMarker ∧ t = s := by
  simp only [BackstopReleaseRoute.check,BackstopRelease.headers,bind_ok_iff,OwnerContext.one,
    requireNonDup_ok_iff,requireWritable_ok_iff,rawLoadU8,SvmStep.ok.injEq] at op
  obtain ⟨_,⟨m,rfl⟩,_,base,later⟩ := op
  obtain ⟨_,c,rfl⟩ := BackstopExitHeader.markers (q:=q.notice) base
  obtain ⟨_,⟨_,rfl⟩,_,⟨a,rfl⟩,_,pos,later⟩ := later
  obtain rfl := BackstopExitHeader.stable pos
  obtain ⟨_,⟨_,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨r,rfl⟩,_,record,later⟩ := later
  obtain rfl := BackstopExitHeader.stable record
  obtain ⟨_,⟨b,rfl⟩,_,budget,_,rfl⟩ := later
  exact ⟨m,c,a,r,b,BackstopExitHeader.stable budget⟩

theorem checked (im : Images s q rt f) :
    check q s = .ok () t ↔ header rt f ∧ t = s := by
  have base (v : SvmState) := BackstopExitHeader.checked (t:=v) im.base
  have pos := BackstopExitHeader.valid (tag:=0x3e53b672c047a967) (size:=157) im.pos im.base.id (by decide)
  have recd := BackstopExitHeader.valid (tag:=0xa82d6fe0ceb6c985) (size:=124) im.member im.base.id (by decide)
  have bud := BackstopExitHeader.valid (tag:=0x462906f4ce9d4e28) (size:=76) im.budget im.base.id (by decide)
  simp only [BackstopReleaseRoute.check,BackstopRelease.headers,bind_ok_iff,OwnerContext.one,
    requireNonDup_ok_iff,requireWritable_ok_iff,rawLoadU8,SvmStep.ok.injEq]
  constructor
  · rintro ⟨_,⟨_,rfl⟩,_,h,more⟩
    obtain ⟨a,rfl⟩ := (base _).mp h
    obtain ⟨_,⟨m,rfl⟩,_,⟨_,rfl⟩,_,hp,more⟩ := more
    obtain ⟨b,rfl⟩ := (pos _).mp hp
    obtain ⟨_,⟨w,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,_,hr,more⟩ := more
    obtain ⟨c,rfl⟩ := (recd _).mp hr
    obtain ⟨_,⟨_,rfl⟩,_,hb,z,rfl⟩ := more
    obtain ⟨d,rfl⟩ := (bud _).mp hb
    exact ⟨⟨a,im.maWrite.mp m,b,im.posWrite.mp w,c,d,im.budgetWrite.mp z⟩,rfl⟩
  · rintro ⟨⟨a,m,b,w,c,d,z⟩,rfl⟩
    exact ⟨_,⟨im.base.margin.info.marker,rfl⟩,_,(base _).mpr ⟨a,rfl⟩,
      _,⟨im.maWrite.mpr m,rfl⟩,_,⟨im.pos.info.marker,rfl⟩,_,(pos _).mpr ⟨b,rfl⟩,
      _,⟨im.posWrite.mpr w,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨im.member.info.marker,rfl⟩,_,(recd _).mpr ⟨c,rfl⟩,
      _,⟨im.budget.info.marker,rfl⟩,_,(bud _).mpr ⟨d,rfl⟩,im.budgetWrite.mpr z,rfl⟩

variable (h : Input s p len xs rt (f.list rest))
include h

theorem many : 6 ≤ xs.length := by
  rw [←h.count,Fixed.list]
  simp

theorem original (op : check (slots p len xs) s = .ok () t) : Original xs := by
  have sz := many h
  obtain ⟨a,b,c,d,e,_⟩ := markers op
  have orig (i : Nat) (lt : i < 6) (k : s.mem (accPtr p xs i) = ABI.nonDupMarker) :=
    BankDescriptor.original h.bank (i:=i) (by omega) (BankObserved.initial s) k
  intro i lt
  rcases show i=0 ∨ i=1 ∨ i=2 ∨ i=3 ∨ i=4 ∨ i=5 by omega with
    rfl|rfl|rfl|rfl|rfl|rfl
  · rw [Bool.eq_false_iff,ne_eq,h.canonical.repeated 0 (by omega)]
    rintro ⟨j,hj,_⟩;omega
  · exact orig 1 lt a
  · exact orig 2 lt b
  · exact orig 3 lt c
  · exact orig 4 lt d
  · exact orig 5 lt e

theorem images (orig : Original xs) : Images s (slots p len xs) rt f := by
  have first : Input s p len xs rt (f.notice.list (f.position::f.membership::f.budget::rest)) := h
  have image (i : Nat) (r : Row) (lt : i < 6) (eq : (f.list rest)[i]? = some r) :
      MakerHeader.Image s (accPtr p xs i) r.raw ∧
      (s.mem (accPtr p xs i+2) ≠ 0 ↔ r.raw.account.writable = true) := by
    have idx := Nat.lt_of_lt_of_le lt (many h)
    rw [Option.some.inj (eq.symm.trans (h.original i idx (orig i lt)))]
    have a := (BankSlot.setup h.bank.wire h.bank.low (BankTable.member idx) (orig i lt)).1
    exact ⟨⟨a.info,Nat.le_trans h.bank.low a.high,a.data,by rw [BankTable.size];exact UInt64.toNat_lt _⟩,
      a.writable⟩
  have pos := image 3 f.position (by decide) rfl
  have bud := image 5 f.budget (by decide) rfl
  exact ⟨BackstopExitInput.images first (fun i lt => orig i (by omega)),pos.1,
    (image 4 f.membership (by decide) rfl).1,bud.1,(image 1 f.margin (by decide) rfl).2,pos.2,bud.2⟩

end Program.BackstopReleaseHeader
