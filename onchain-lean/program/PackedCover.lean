import PackedSuffix

namespace Program.PackedCover
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedRule (pageSeeds reconciled indexed)
open PackedPlan (header distinct)
open StartRule (fresh)
open AccountView (keyPtr dataPtr)
open GovernCheck (Spec)
open PackedOther (owned belongs)
open BankTable (descriptor)
open StartInput (Input slot)
open PackedExplain (depth)
open PackedSpace (Suffix)
open PackedInput (separate)
variable {s t : SvmState} {x m pos y p pid : Ptr} {a b c d sys other : Row} {rt : StartRule.Runtime}
    {rows tail : List Row} {xs : List SerializedAccSpec} {len : Ptr} {r : Ptr} {n : UInt8} {i : Nat}
    {rest : List Row} {h : Ptr}

/-- A duplicate has no separate payload. The host snapshot must
project the same bank account for each occurrence of one key. -/
structure Common (rows : List Row) : Prop where
  payer : ∀ a rest, rows = a::rest → a.raw.data = []
  same : ∀ x ∈ rows, ∀ y ∈ rows, x.raw.account.key = y.raw.account.key →
    x.raw.data = y.raw.data ∧ x.raw.executable = y.raw.executable

theorem original (q : Input s p len xs rt [a,b,c,d,sys,other])
    (common : Common [a,b,c,d,sys,other]) (head : header rt a b c) (fr : fresh d sys)
    (ok : indexed rt b.raw c.raw other.raw n) : (descriptor xs 5).isDup = false := by
  have sz : xs.length = 6 := q.count.symm
  have bad (x : Row) (mem : x ∈ [a,b,c,d,sys,other]) (eq : x.raw.account.key = other.raw.account.key) :
      x.raw.data.length = 6349 ∧ x.raw.executable = false := by
    obtain ⟨data,off⟩ := common.same x mem other (by simp) eq
    exact ⟨data ▸ ok.2.2.1,off.trans ok.2.1⟩
  have len1 := head.1.2.2.2.1
  have len2 := head.2.2.1
  rw [Bool.eq_false_iff,ne_eq,q.canonical.repeated 5 (by omega)]
  rintro ⟨i,lt,eq⟩
  rcases show i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 by omega with rfl|rfl|rfl|rfl|rfl
  · have no := (bad a (by simp) eq).1
    rw [common.payer a _ rfl] at no
    contradiction
  · have := (bad b (by simp) eq).1
    omega
  · have := (bad c (by simp) eq).1
    omega
  · have no := (bad d (by simp) eq).1
    rw [fr.2.2.1] at no
    contradiction
  · have no := (bad sys (by simp) eq).2
    rw [fr.2.2.2.2.2.2] at no
    contradiction

structure View (t : SvmState) (m pos pid : Ptr) (rt : StartRule.Runtime) (b c : Row) : Prop where
  ma : Address.Stored t (keyPtr m) b.raw.account.key
  ip : Address.Stored t (keyPtr pos) c.raw.account.key
  data : BytesAt t (dataPtr pos) c.raw.data
  high : t.stackSp.toNat ≤ (dataPtr pos).toNat
  len : c.raw.data.length = 157
  id : Address.Stored t pid rt.env.program
  low : t.stackSp.toNat ≤ ACC_MEM_LO.toNat
  room : 120 ≤ t.stackSp.toNat

def Lookup (t : SvmState) (r pid : Ptr) (rt : StartRule.Runtime) (b c : Row)
    (n : UInt8) (tail : List Row) : Prop :=
  ∀ other, tail = [other] → t.mem r = ABI.nonDupMarker →
    owned rt other.raw → belongs other.raw b c n →
    PackedFind.result t (dataPtr r) pid = rt.find (pageSeeds b.raw c.raw (byte other.raw 106))

theorem checked (q : Input s p len xs rt (a::b::c::d::sys::tail))
    (common : Common (a::b::c::d::sys::tail)) (diff : distinct a b c d sys)
    (head : header rt a b c) (fr : fresh d sys)
    (keep : Suffix s t (accPtr p xs 4)) (view : View t m pos pid rt b c)
    (svc : Lookup t (accPtr p xs 5) pid rt b c n tail) :
    Spec t (PackedStart.explain (accPtr p xs 4) m pos pid (UInt64.ofNat xs.length) n t)
      (depth tail) (reconciled rt b.raw c.raw n tail = true) := by
  have sz := q.count
  have cursor := PackedSuffix.cursor q diff keep
  match tail with
  | [] =>
    rw [show xs.length = 5 from sz.symm]
    exact PackedExplain.first view.data view.len
  | [other] =>
    have six : xs.length = 6 := sz.symm
    have idx : 5 < xs.length := by omega
    have mark := PackedSuffix.marker q keep idx
    rw [six]
    refine PackedExplain.second cursor ?_ (fun ok => mark.mpr (original q common head fr ok))
    intro hit
    have orig := mark.mp hit
    have fit := (BankLayout.slot q.bank.wire (BankTable.member idx) orig).2.2.2.2
    obtain ⟨im,size⟩ := slot q (r := other) idx orig rfl
    exact ⟨PackedSuffix.carried keep (BankFundSpace.monotone q.bank (by decide) (by omega))
      (by omega) im,by rw [size];exact UInt64.toNat_lt _,view.ma,view.ip,view.data,
      view.high,view.len,view.id,view.low,view.room,svc other rfl hit⟩
  | _::_::_ =>
    have cnt := MakerRoute.countEq q.bank.wire
    simp only [List.length_cons] at sz
    apply PackedExplain.excess cursor
    · intro h;rw [h,show (5:Ptr).toNat = 5 by rfl] at cnt;omega
    · intro h;rw [h,show (6:Ptr).toNat = 6 by rfl] at cnt;omega

end Program.PackedCover
