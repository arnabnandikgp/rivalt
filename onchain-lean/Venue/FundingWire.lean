import Venue.Epoch

/-! Sampling trusts the authorized reporter for depth and universe completeness.
Only the accumulator changes on a sample. Finalization also advances risk and
may carry forward the newest mark for the next epoch. -/
namespace Venue.FundingWire
open CashWire Wire CashAccounts Governance Creation Epoch

def enc (k : Nat) (x : Int) := encode k (x % 256^k).toNat
def int (a : Raw) (i n : Nat) := RiskWire.signed a.data i n
def config (f : Raw) := schedule (byte f 42 == 1) (read f.data 51 2)
def offset (f : Raw) := 67 + 4 * read f.data 63 4
def acc (x : Raw) : Acc :=
  ⟨word x 50,int x 58 8,int x 66 16,int x 82 16,read x.data 98 4⟩

def context (e : Env) (d m a f x : Raw) :=
  domain e d && market e d m && risk e d m a && byte a 10 == 2 && Observation.funding e m f &&
    record e x [seed "fund_acc",field m 42 4] 150 [251,204,54,250,248,132,212,22] &&
    key x 10 == m.account.key && x.account.writable && word x 42 == word a 197 &&
    (config f).seconds ≤ (int a 205 8) && (config f).cap ≤ 10000 &&
    Portfolio.within (int a 181 16) scale

def publication (slot : Nat) (time : Int) (now : RiskWire.Clock) : Bool :=
  slot ≤ now.slot && now.slot - slot ≤ 800 && 0 ≤ time && time ≤ now.time && now.time - time ≤ 120

def report (now : RiskWire.Clock) (a f x : Raw) (ix : Bytes) : Bool :=
  let seen : RiskWire.Clock := ⟨read ix 24 8,RiskWire.signed ix 32 8⟩
  let stop := int a 205 8
  let start := stop - (config f).seconds
  let k := offset f
  let published := read a.data 119 8
  let time := int a 127 8
  read ix 8 8 == read a.data 197 8 && read ix 16 8 == read x.data 50 8 &&
    read ix 40 8 == read a.data 111 8 && read ix 48 32 == read a.data 79 32 &&
    read ix 80 8 == read f.data 55 8 && read ix 88 8 == read f.data 43 8 &&
    read ix 136 32 != 0 && now.time < stop &&
    publication seen.slot seen.time now && Observation.recent now published time &&
    publication published time seen && start ≤ seen.time && int f (k+72) 8 ≤ seen.time &&
    read f.data (k+80) 8 ≤ seen.slot &&
    (read x.data 118 32 == 0 || (read x.data 102 8 < seen.slot && int x 110 8 < seen.time))

def sample (e : Env) (reporter m st role a f x : Raw) (ix : Bytes) : Option (Raw × Bytes) := do
  let t := e.clock
  guard (reporter.signer && key role 42 == reporter.account.key && field role 74 4 == field m 42 4 &&
    byte role 78 == 1 && byte role 87 == 1 && t.time < int role 79 8 &&
    word a 169 == word st 42 && key a 79 == key m 47 && 0 < word a 111 &&
    report t a f x ix && 0 < int a 135 16)
  let cfg := config f
  let a0 := acc x
  let start := int a 205 8 - cfg.seconds
  let p ← premium ⟨read f.data 43 8,(int a 135 16).toNat,read f.data 53 2,read ix 96 8,
    read ix 104 8,read ix 112 8,read ix 128 8,read ix 120 8⟩
  guard (p.ticks.natAbs ≤ 10^21 && start ≤ t.time && (a0.seq == 0 || a0.accepted < t.time))
  let (integral,covered) ← through cfg start t.time a0
  let next ← Transfer.next a0.seq
  let seq := encode 8 next.toNat
  let observed := (ix.drop 24).take 16
  let digest := ix.drop 136
  let data := seq ++ enc 8 t.time ++ enc 16 p.ticks ++ enc 16 integral ++ encode 4 covered ++ observed ++ digest
  let event := [127,80,202,88,99,228,212,75,7] ++ field m 42 4 ++ asBytes reporter.account.key ++
    field x 42 8 ++ seq ++ encode 8 t.slot ++ enc 8 t.time ++ observed ++
    (ix.drop 88).take 16 ++ (ix.drop 120).take 16 ++ (ix.drop 104).take 16 ++
    field a 135 16 ++ field a 79 40 ++ field f 55 8 ++ digest ++ enc 16 p.ticks ++
    enc 16 p.remainder ++ encode 16 p.denominator ++ encode 4 covered ++ enc 16 integral
  return ({x with data := put x.data 50 data},event)

def validMark (f : Raw) (stop : Int) :=
  let k := offset f
  let price := int f k 16
  let published := int f (k+16) 8
  let accepted := int f (k+24) 8
  0 < price && 0 ≤ published && published ≤ accepted && accepted ≤ stop && stop-published ≤ 600

def carry (f a : Raw) (stop : Int) : Raw :=
  let k := offset f
  let accepted := int f (k+72) 8
  if 0 < word a 111 && accepted ≤ stop then
    {f with data := put f.data k (field a 135 16 ++ field a 127 8 ++ field f (k+72) 8 ++ field a 79 40)}
  else f

structure Final where
  risk : Raw
  fund : Raw
  accumulator : Raw
  event : Bytes

def finish (t : RiskWire.Clock) (m a f x : Raw) (epoch : Nat) : Option Final := do
  let stop := int a 205 8
  let cfg := config f
  let k := offset f
  let price := (int f k 16).toNat
  let initial : Rivalt.Funding.Index := ⟨read a.data 197 8,int a 181 16⟩
  guard (cfg.seconds ≤ stop && stop ≤ t.time)
  let (integral,covered) ← through cfg (stop - cfg.seconds) stop (acc x)
  let decision ← settle initial cfg epoch t.time.toNat stop.toNat price integral covered (validMark f stop)
  let next := stop + cfg.seconds
  let inc := decision.increment
  guard ((decision.reason != 0 || price ≤ limit) && decision.index.epoch < 2^64 &&
    next < 2^63 && Portfolio.within inc.ticks scale && Portfolio.within decision.index.ticks scale)
  let seq ← Transfer.next (word a 230)
  let index := enc 16 decision.index.ticks
  let number := encode 8 decision.index.epoch
  let data := write64 (put a.data 181 (index ++ number ++ enc 8 next)) 230 seq
  let event := [134,79,94,217,14,226,241,93,7] ++ field m 42 4 ++ field a 197 16 ++
    encode 8 t.slot ++ enc 8 t.time ++ [decision.reason] ++ field f k 72 ++
    encode 4 cfg.seconds ++ encode 2 cfg.cap ++ encode 4 covered ++ enc 16 integral ++
    field a 181 16 ++ enc 16 inc.ticks ++ enc 16 inc.remainder ++ encode 16 inc.denominator ++
    index ++ enc 8 next ++ encode 8 seq.toNat
  return ⟨{a with data},carry f a next,{x with data := put x.data 42 (number ++ zeros 52)},event⟩

/- The signed message may continue past the declared fixed-width arguments.
The receiver address follows the full message on the bank. -/
def arguments (ix : Bytes) : Bytes :=
  if ix.take 8 = [200,146,177,112,25,101,75,45] then ix.take 168
  else if ix.take 8 = [129,81,184,191,58,224,149,90] then ix.take 16
  else ix

def dispatch (e : Env) (ix : Bytes) (xs : List Raw) : Option (List Raw × List Bytes) := do
  match xs with
  | [r,d,m,st,b,a,f,x] =>
    guard (ix.length == 168 && ix.take 8 == [200,146,177,112,25,101,75,45] &&
      context e d m a f x && state e m st && role e d b)
    let (post,event) ← sample e r m st b a f x ix
    return ([r,d,m,st,b,a,f,post],[event])
  | [d,m,a,f,x] =>
    guard (ix.length == 16 && ix.take 8 == [129,81,184,191,58,224,149,90] &&
      context e d m a f x && a.account.writable && f.account.writable)
    let out ← finish e.clock m a f x (read ix 8 8)
    return ([d,m,out.risk,out.fund,out.accumulator],[out.event])
  | _ => none

theorem boundReport {now : RiskWire.Clock} {a f x : Raw} {ix : Bytes}
    (h : report now a f x ix) :
    read ix 8 8 = read a.data 197 8 ∧ read ix 16 8 = read x.data 50 8 ∧
    read ix 40 8 = read a.data 111 8 ∧ read ix 48 32 = read a.data 79 32 ∧
    read ix 80 8 = read f.data 55 8 ∧ read ix 88 8 = read f.data 43 8 ∧
    now.time < int a 205 8 ∧ read ix 136 32 ≠ 0 ∧
    (read x.data 118 32 ≠ 0 → read x.data 102 8 < read ix 24 8 ∧
      int x 110 8 < RiskWire.signed ix 32 8) := by
  simp [report] at h
  grind

theorem epochFrame {t : RiskWire.Clock} {m a f x : Raw} {epoch : Nat} {out : Final}
    (h : finish t m a f x epoch = some out) (size : a.data.length = 243)
    (sizeAcc : x.data.length = 150) :
    (out.risk.data.take 181 = a.data.take 181) ∧
    read out.risk.data 213 17 = read a.data 213 17 ∧
    (word out.risk 230).toNat = (word a 230).toNat + 1 ∧
    out.risk.data.drop 238 = a.data.drop 238 ∧
    out.accumulator.data.drop 102 = x.data.drop 102 ∧
    read out.accumulator.data 42 8 = epoch + 1 ∧
    read out.accumulator.data 50 52 = 0 := by
  simp [finish,guard,Option.bind_eq_some_iff,Prod.exists] at h
  obtain ⟨_,i,c,_,decision,hd,ok,seq,hseq,rfl⟩ := h
  have he := (advances hd).2.2.1
  have bound : decision.index.epoch < 256^8 := by grind
  let v := enc 16 decision.index.ticks ++ (encode 8 decision.index.epoch ++
    enc 8 (int a 205 8 + (config f).seconds))
  have w : v.length = 32 := by simp [v,enc,width]
  let b := put a.data 181 v
  have hb := overwrite a.data v 181 (by omega)
  dsimp only at hb
  rw [w] at hb
  have len : b.length = 243 := hb.1.trans size
  have hr := overwrite b (encode 8 seq.toNat) 230 (by rw [width]; omega)
  dsimp only at hr
  rw [width] at hr
  let q := encode 8 decision.index.epoch ++ zeros 52
  have wq : q.length = 60 := by simp [q,zeros,width]
  have hq := overwrite x.data q 42 (by omega)
  dsimp only at hq
  rw [wq] at hq
  have cut (xs : Bytes) : (xs.take 230).take 181 = xs.take 181 := by rw [List.take_take]; rfl
  have partialRead (xs : Bytes) : Wire.read xs 42 8 = decode (((xs.drop 42).take 60).take 8) := by
    rw [Wire.read,List.take_take]; rfl
  have clearRead (xs : Bytes) : Wire.read xs 50 52 = decode (((xs.drop 42).take 60).drop 8) := by
    rw [Wire.read,List.drop_take,List.drop_drop]
  have hi := congrArg (List.drop 25) hb.2.2.2
  rw [List.drop_drop,List.drop_drop] at hi
  refine ⟨?_,?_,?_,hr.2.2.2.trans hi,hq.2.2.2,?_,?_⟩
  · change (put b 230 (encode 8 seq.toNat)).take 181 = _
    rw [← cut,hr.2.1,cut]; exact hb.2.1
  · rw [disjoint64 b 230 seq (by omega) 213 17 (by decide)]
    exact disjointPut a.data v 181 213 17 (by omega) (by omega)
  · simp only [word]
    rw [read_write64 b 230 seq (by omega),UInt64.ofNat_toNat]; exact Transfer.next_iff.mp hseq
  · rw [partialRead,hq.2.2.1]
    have cut8 : q.take 8 = encode 8 decision.index.epoch := by
      simpa only [q,width] using List.take_left (l₁ := encode 8 decision.index.epoch) (l₂ := zeros 52)
    rw [cut8,roundTrip _ _ bound,he]
  · rw [clearRead,hq.2.2.1]
    have cut8 : q.drop 8 = zeros 52 := by
      simpa only [q,width] using List.drop_left (l₁ := encode 8 decision.index.epoch) (l₂ := zeros 52)
    rw [cut8]; decide

end Venue.FundingWire
