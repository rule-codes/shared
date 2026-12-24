#if Source
    struct Call<Input: Sendable, Output: Sendable>: Sendable {
        let input: Input

        private let answer: CheckedContinuation<Result<Output, Refused>, Never>
    }

    extension Call {

        static func ask(_ input: Input, _ calls: AsyncStream<Call>.Continuation) async throws(Refused) -> Output {
            let result = await withCheckedContinuation { answer in
                _ = calls.yield(Call(input: input, answer: answer))
            }
            return try result.get()
        }

        func give(_ output: Output) { answer.resume(returning: .success(output)) }

        func refuse() { answer.resume(returning: .failure(Refused())) }
    }
#endif
