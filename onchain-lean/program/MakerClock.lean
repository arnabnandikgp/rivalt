import MakerVerdict

namespace Program.MakerClock
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic

open GovernInput

structure Input (s : SvmState) (actor book acc ix : Ptr) (e : MakerRule.Env)
    (who b a : Raw) (msg : Bytes) : Prop where
  signer : who.signer = true
  actorKey : Address.Stored s (name actor) who.account.key
  bookKey : Address.Stored s (name book) b.account.key
  order : (name book).toNat+32 ≤ (data acc).toNat
  bookData : BytesAt s (data book) b.data
  above : s.stackSp.toNat ≤ (data book).toNat
  price : BytesAt s (data acc) a.data
  instruction : BytesAt s ix msg
  high : s.stackSp.toNat ≤ ix.toNat
  size : 619 ≤ b.data.length
  priceSize : 82 ≤ a.data.length
  width : 32 ≤ msg.length
  slotEq : s.slot = e.slot
  timeEq : s.unixTimestamp.toBitVec.toInt = e.unix
  room : 144 ≤ s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat

def ptr (s : SvmState) := s.stackSp-40
def start (s : SvmState) := {s with stackSp := ptr s}
def stamp (s : SvmState) := ObserveTime.stamp (start s) (ptr s)

theorem clockFrame (h : Input s actor book acc ix e who b a msg) :
    getClock (ptr s) (start s) = .ok 0 (stamp s) ∧ Frame s (stamp s) 40 ∧
    ObserveTime.Values (stamp s) (ptr s) ⟨e.slot.toNat,e.unix⟩ := by
  have room := h.room
  have level : (ptr s).toNat+40 = s.stackSp.toNat := by
    unfold ptr
    rw [u64_sub_toNat_noWrap (by change 40 ≤ _;omega),show (40:Ptr).toNat = 40 by rfl]
    omega
  have place : ObserveTime.Place (ptr s) := by
    have bound := h.below
    have fit := s.stackSp.toNat_lt
    have := h.aligned
    exact ⟨by intro z;rw [z] at level;change 0+40 = _ at level;omega,by omega,by omega,by omega⟩
  obtain ⟨call,result⟩ := ObserveTime.read (s := start s) (c := ⟨e.slot.toNat,e.unix⟩)
    place (congrArg UInt64.toNat h.slotEq) h.timeEq
  have sp : (stamp s).stackSp = ptr s := result.sp
  have fr : Frame s (stamp s) 40 :=
    ⟨by rw [sp,level],fun j hi => result.keep _ (by omega),result.quiet⟩
  exact ⟨call,fr,result.data⟩

theorem inputs (h : Input s actor book acc ix e who b a msg)
    (fr : Frame s t 40) (v : ObserveTime.Values t clk ⟨e.slot.toNat,e.unix⟩) :
    MakerDecision.Input t actor book acc ix clk e who b a msg := by
  have level := fr.level
  have room := h.room
  have key := keyAfter h.bookKey fr
  have hi := h.bookKey.above
  have ord := h.order
  exact ⟨⟨key.bytes,OwnerScratch.keepInput h.price (by omega) (GovernInput.below fr),
    h.priceSize,by omega,key.above,h.order⟩,(keyAfter h.actorKey fr).bytes.data,
    OwnerScratch.keepInput h.bookData h.above (GovernInput.below fr),
    OwnerScratch.keepInput h.instruction h.high (GovernInput.below fr),h.size,h.width,h.signer,v⟩

theorem bind {α β : Type} {op : SolanaM α} {x : α} (h : op s = .ok x t)
    (k : α → SolanaM β) : (op >>= k) s = k x t := by
  simp only [Bind.bind,SolanaM.bind,h]

theorem run (call : getClock (ptr s) (start s) = .ok 0 t) :
    MakerPublish.update actor book acc ix s = checks actor book acc ix (ptr s) t := by
  have alloc : stackAlloc 40 s = .ok (ptr s) (start s) := rfl
  have ok : Owner.check ((0:Ptr) == 0) t = .ok () t := rfl
  rw [splitUpdate,bind alloc,bind call,bind ok]

theorem read (h : Input s actor book acc ix e who b a msg) :
    MakerPublish.update actor book acc ix s = checks actor book acc ix (ptr s) (stamp s) ∧
    Frame s (stamp s) 40 ∧ MakerDecision.Input (stamp s) actor book acc ix (ptr s) e who b a msg := by
  obtain ⟨call,fr,v⟩ := clockFrame h
  exact ⟨run call,fr,inputs h fr v⟩

end Program.MakerClock
