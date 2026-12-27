import Venue.Owner

/-! An attachment adds one zeroed 96-byte slot. The generation starts at one.
The trailing session follows the vector and the remaining padding is opaque. -/
namespace Venue.Membership
open Wire CashAccounts CashWire RiskWire

abbrev Slot := Nat × Bytes
def fresh (id : UInt32) : Slot :=
  (id.toNat, encode 4 id.toNat ++ List.replicate 72 0 ++ encode 8 1 ++ List.replicate 12 0)

def before (x y : Slot) : Prop := x.1 < y.1

def insert (x : Slot) : List Slot → List Slot
  | [] => [x]
  | a :: as => if x.1 < a.1 then x :: a :: as else a :: insert x as

theorem retained (x : Slot) (xs : List Slot) : (insert x xs).Perm (x :: xs) := by
  induction xs with
  | nil => exact .refl _
  | cons a as ih =>
    rw [insert]
    split
    · exact .refl _
    · exact (ih.cons a).trans (.swap x a as)

theorem ordered {x : Slot} {xs : List Slot} (sorted : xs.Pairwise before)
    (unique : x.1 ∉ xs.map Prod.fst) : (insert x xs).Pairwise before := by
  induction xs with
  | nil => simp [insert]
  | cons a as ih =>
    rw [List.pairwise_cons] at sorted
    simp only [List.map_cons, List.mem_cons, not_or] at unique
    rw [insert]
    split
    · next h =>
      rw [List.pairwise_cons]
      refine ⟨?_, List.pairwise_cons.mpr sorted⟩
      intro b hb
      rcases List.mem_cons.mp hb with rfl|hb
      · exact h
      · exact Nat.lt_trans h (sorted.1 b hb)
    · next h =>
      rw [List.pairwise_cons]
      refine ⟨?_, ih sorted.2 unique.2⟩
      intro b hb
      rcases List.mem_cons.mp ((retained _ _).mem_iff.mp hb) with rfl|hb
      · unfold before; omega
      · exact sorted.1 b hb

def add (xs : List Slot) (id : UInt32) (session seq : UInt64) :
    Option (List Slot × UInt64) := do
  guard (session == 0 && xs.length < 16 && !(xs.map Prod.fst).contains id.toNat)
  return (insert (fresh id) xs, ← Transfer.next seq)

theorem add_iff {xs ys : List Slot} {id : UInt32} {session seq next : UInt64} :
    add xs id session seq = some (ys,next) ↔
    session = 0 ∧ xs.length < 16 ∧ id.toNat ∉ xs.map Prod.fst ∧
    next.toNat = seq.toNat + 1 ∧ ys = insert (fresh id) xs := by
  simp [add, Option.bind_eq_some_iff, guard, Transfer.next_iff]
  grind

theorem attach {xs ys : List Slot} {id : UInt32} {session seq next : UInt64}
    (h : add xs id session seq = some (ys,next)) (sorted : xs.Pairwise before) :
    ys.length ≤ 16 ∧ ys.length = xs.length + 1 ∧ (ys.map Prod.fst).Nodup ∧
    ys.Pairwise before ∧ ys.Perm (fresh id :: xs) := by
  obtain ⟨_,hn,hu,_,rfl⟩ := add_iff.mp h
  have hs := ordered (x := fresh id) sorted hu
  have hp := retained (fresh id) xs
  refine ⟨?_, hp.length_eq, ?_, hs, hp⟩
  · rw [hp.length_eq, List.length_cons]; omega
  · rw [List.Nodup, List.pairwise_map]
    exact hs.imp (fun h => Nat.ne_of_lt h)

def slots (m : Raw) : List Slot :=
  (List.range (read m.data 150 4)).map fun i =>
    ((marketAt m i).toNat, (m.data.drop (154 + 96*i)).take 96)

def pack (xs : List Slot) : Bytes :=
  encode 4 xs.length ++ (xs.map Prod.snd).flatten ++ encode 8 0

def update (m : Raw) (id : UInt32) : Option Raw := do
  let (ys,seq) ← add (slots m) id (word m (154 + 96 * read m.data 150 4)) (word m 101)
  return {m with data := put (write64 m.data 101 seq) 150 (pack ys)}

def run (r : Runtime) (owner m market : Raw) : Option Raw := do
  let id := UInt32.ofNat (read market.data 42 4)
  guard (Owner.margin r owner m && byte m 78 == 1 &&
    schema r market 83 [219,190,213,55,0,227,198,154] && key market 10 == key m 10 &&
    byte market 46 == 1 && r.derive (.market id) (byte market 9) == some market.account.key)
  update m id

def dispatch (r : Runtime) (now : Clock) (ix : Bytes) (xs : List Raw) :
    Option (List Raw × List Bytes) := do
  if ix == [116,223,191,72,63,82,23,90] then
    let [owner,m,market] := xs | none
    return ([owner,← run r owner m market,market],[])
  Owner.dispatch r now ix xs

theorem packedSize (xs : List Slot) (widths : ∀ x ∈ xs, x.2.length = 96) :
    (pack xs).length = 12 + 96 * xs.length := by
  have blocks : (xs.map Prod.snd).flatten.length = 96 * xs.length := by
    induction xs with
    | nil => rfl
    | cons a as ih =>
      simp only [List.map_cons, List.flatten_cons, List.length_append, List.length_cons,
        widths a (by simp), ih (fun x h => widths x (by simp [h]))]
      omega
  simp only [pack, List.length_append, width, blocks]
  omega

theorem slotWidth (m : Raw) (size : m.data.length = 1698) (bound : read m.data 150 4 ≤ 16) :
    ∀ x ∈ slots m, x.2.length = 96 := by
  intro x hx
  simp only [slots, List.mem_map, List.mem_range] at hx
  obtain ⟨i,hi,rfl⟩ := hx
  simp only [List.length_take, List.length_drop]
  omega

theorem updateFrame {m out : Raw} {id : UInt32} (size : m.data.length = 1698)
    (sorted : (slots m).Pairwise before) (h : update m id = some out) :
    out.account = m.account ∧ out.data.length = 1698 ∧
    out.data.take 101 = m.data.take 101 ∧
    (out.data.drop 109).take 41 = (m.data.drop 109).take 41 ∧
    (word out 101).toNat = (word m 101).toNat + 1 ∧
    ∃ ys : List Slot, ys.Perm (fresh id :: slots m) ∧ (ys.map Prod.fst).Nodup ∧
      ys.Pairwise before ∧ ys.length ≤ 16 ∧
      (out.data.drop 150).take (12 + 96 * ys.length) = pack ys ∧
      out.data.drop (162 + 96 * ys.length) = m.data.drop (162 + 96 * ys.length) := by
  simp [update, Option.bind_eq_some_iff, Prod.exists] at h
  obtain ⟨ys,s,ha,rfl⟩ := h
  obtain ⟨bound,_,hu,hs,hp⟩ := attach ha sorted
  obtain ⟨_,hn,_,hseq,_⟩ := add_iff.mp ha
  simp [slots] at hn
  have widths : ∀ x ∈ ys, x.2.length = 96 := by
    intro x hx
    rcases List.mem_cons.mp (hp.mem_iff.mp hx) with rfl|hx
    · simp [fresh, width]
    · exact slotWidth m size (by omega) x hx
  have plen := packedSize ys widths
  let a := write64 m.data 101 s
  have la : a.length = 1698 := (length64 _ _ _ (by omega)).trans size
  have header := overwrite m.data (encode 8 s.toNat) 101 (by rw [width]; omega)
  have body := overwrite a (pack ys) 150 (by omega)
  dsimp only at header body
  rw [width] at header
  have pre : a.take 101 = m.data.take 101 := header.2.1
  have tail : a.drop 109 = m.data.drop 109 := header.2.2.2
  have below (xs : Bytes) : (xs.take 150).take 101 = xs.take 101 := by rw [List.take_take]; rfl
  have term (xs : Bytes) : ((xs.take 150).drop 109).take 41 = (xs.drop 109).take 41 := by
    rw [List.drop_take,List.take_take]; rfl
  have sub (xs : Bytes) : Wire.read xs 101 8 = Wire.read (xs.take 150) 101 8 := by
    rw [Wire.read,Wire.read,List.drop_take,List.take_take]; rfl
  refine ⟨rfl,body.1.trans la,?_,?_,?_,ys,hp,hu,hs,bound,?_,?_⟩
  · rw [← below,body.2.1,below,pre]
  · rw [← term,body.2.1,term,tail]
  · simp only [word]
    rw [sub,body.2.1,← sub,read_write64 _ _ _ (by omega)]
    simpa only [word,UInt64.ofNat_toNat] using hseq
  · rw [← plen]; exact body.2.2.1
  · have after := congrArg (List.drop (53 + 96 * ys.length)) tail
    rw [List.drop_drop,List.drop_drop] at after
    rw [show 162 + 96 * ys.length = 150 + (pack ys).length by omega,body.2.2.2,
      show 150 + (pack ys).length = 109 + (53 + 96 * ys.length) by omega]
    exact after

end Venue.Membership
